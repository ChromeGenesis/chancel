part of 'bible_engine.dart';

/// Owns the on-device semantic vector search runtime (ONNX embeddings).
class _BibleVectorSearch {
  // Semantic Vector Search Runtime
  static OrtSession? _ortSession;
  static Map<String, int>? _vocab;
  static Float32List? _verseVectorsFloat32;
  static List<String>? _verseRefs;
  static bool _isVectorEngineLoaded = false;
  static bool _isLoadingVectors = false;

  static Future<void> ensureVectorEngineLoaded() async {
    if (_isVectorEngineLoaded || _isLoadingVectors) return;
    _isLoadingVectors = true;
    try {
      // 1. Init ONNX Runtime environment
      OrtEnv.instance.init();

      // 2. Load Model Session
      final rawModel = await rootBundle.load(AppAssets.onnxModel);
      final sessionOptions = OrtSessionOptions();
      _ortSession = OrtSession.fromBuffer(
        rawModel.buffer.asUint8List(),
        sessionOptions,
      );

      // 3. Load Vocab
      final vocabStr = await rootBundle.loadString(AppAssets.onnxVocab);
      final lines = vocabStr.split('\n');
      _vocab = {};
      for (int i = 0; i < lines.length; i++) {
        final line = lines[i].trim();
        if (line.isNotEmpty) _vocab![line] = i;
      }

      // 4. Load Verse Reference Index
      final refsStr = await rootBundle.loadString(AppAssets.bibleRefsJson);
      final List<dynamic> refsRaw = json.decode(refsStr);
      _verseRefs = refsRaw.map((e) => e.toString()).toList();

      // 5. Load Binary Vectors (float16 to float32 expansion)
      final vectorBytes = await rootBundle.load(AppAssets.bibleVectorsBin);
      final byteData = vectorBytes.buffer.asByteData(vectorBytes.offsetInBytes, vectorBytes.lengthInBytes);
      final totalElements = vectorBytes.lengthInBytes ~/ 2;
      final f32 = Float32List(totalElements);

      for (int i = 0; i < totalElements; i++) {
        final uint16 = byteData.getUint16(i * 2, Endian.little);
        f32[i] = _halfToFloat(uint16);
      }
      _verseVectorsFloat32 = f32;
      _isVectorEngineLoaded = true;
    } catch (e) {
      debugPrint('Vector Engine loading info/fallback: $e');
    } finally {
      _isLoadingVectors = false;
    }
  }

  /// Converts IEEE 754 half-precision float (16-bit) to 32-bit float
  static double _halfToFloat(int h) {
    final s = (h >> 15) & 0x0001;
    final e = (h >> 10) & 0x001f;
    final f = h & 0x03ff;

    if (e == 0) {
      if (f == 0) {
        return s == 1 ? -0.0 : 0.0;
      }
      return (s == 1 ? -1.0 : 1.0) * math.pow(2, -14) * (f / 1024.0);
    } else if (e == 31) {
      return f == 0
          ? (s == 1 ? double.negativeInfinity : double.infinity)
          : double.nan;
    }
    return (s == 1 ? -1.0 : 1.0) * math.pow(2, e - 15) * (1.0 + f / 1024.0);
  }

  /// Runs on-device embedding inference for a query and returns top matching
  /// verse references together with their cosine similarity scores.
  static Future<List<({String reference, double score})>> searchSemanticVectors(
    String query, {
    int topK = 5,
    double minScore = 0.45,
  }) async {
    await ensureVectorEngineLoaded();
    if (!_isVectorEngineLoaded || _ortSession == null || _vocab == null || _verseVectorsFloat32 == null || _verseRefs == null) {
      return [];
    }

    try {
      // 1. Tokenize query
      const maxLen = 64;
      final clean = query.toLowerCase().replaceAll(RegExp(r'[\p{P}]+', unicode: true), ' ').trim();
      final words = clean.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

      // Guard: out-of-vocabulary words collapse the query embedding to
      // '[UNK]' noise, so the model can't tell "queen of Sheba" from any
      // other royal person and ranks unrelated verses (e.g. the "king of X"
      // list in Joshua 12) above real keyword matches. Only trust the
      // embedding when every significant word is known to the model.
      final significantWords =
          words.where((w) => w.length > 2 && !_kStopWords.contains(w));
      if (significantWords.any((w) => !_vocab!.containsKey(w))) {
        return [];
      }

      final tokens = ['[CLS]'];
      for (final w in words) {
        tokens.add(_vocab!.containsKey(w) ? w : '[UNK]');
      }
      tokens.add('[SEP]');

      final inputIds = Int64List(maxLen);
      final attentionMask = Int64List(maxLen);
      final tokenTypeIds = Int64List(maxLen);

      for (int i = 0; i < maxLen; i++) {
        if (i < tokens.length) {
          inputIds[i] = _vocab![tokens[i]] ?? 100;
          attentionMask[i] = 1;
        } else {
          inputIds[i] = 0;
          attentionMask[i] = 0;
        }
        tokenTypeIds[i] = 0;
      }

      // 2. Execute ONNX inference
      final inputOrt = OrtValueTensor.createTensorWithDataList(inputIds, [1, maxLen]);
      final maskOrt = OrtValueTensor.createTensorWithDataList(attentionMask, [1, maxLen]);
      final typeOrt = OrtValueTensor.createTensorWithDataList(tokenTypeIds, [1, maxLen]);
      final runOptions = OrtRunOptions();

      final outputs = _ortSession!.run(runOptions, {
        'input_ids': inputOrt,
        'attention_mask': maskOrt,
        'token_type_ids': typeOrt,
      });

      inputOrt.release();
      maskOrt.release();
      typeOrt.release();
      runOptions.release();

      if (outputs.isEmpty) return [];

      final tensor = outputs[0]?.value as List<dynamic>?;
      if (tensor == null) return [];

      // 3. Mean Pooling over non-padded tokens
      const dim = 384;
      final qVec = Float32List(dim);
      int validTokenCount = 0;

      for (int t = 0; t < maxLen && t < tokens.length; t++) {
        validTokenCount++;
        final tokenEmbeds = tensor[0][t] as List<dynamic>;
        for (int d = 0; d < dim; d++) {
          qVec[d] += (tokenEmbeds[d] as num).toDouble();
        }
      }

      if (validTokenCount > 0) {
        for (int d = 0; d < dim; d++) {
          qVec[d] /= validTokenCount;
        }
      }

      // L2 Normalize
      double normSq = 0.0;
      for (int d = 0; d < dim; d++) {
        normSq += qVec[d] * qVec[d];
      }
      final norm = math.sqrt(normSq);
      if (norm > 0) {
        for (int d = 0; d < dim; d++) {
          qVec[d] /= norm;
        }
      }

      // 4. Dot Product Against Precomputed 31,102 Verses
      final totalVerses = _verseRefs!.length;
      final scores = <({int index, double score})>[];

      for (int i = 0; i < totalVerses; i++) {
        final offset = i * dim;
        double dot = 0.0;
        for (int d = 0; d < dim; d++) {
          dot += _verseVectorsFloat32![offset + d] * qVec[d];
        }
        if (dot >= minScore) {
          scores.add((index: i, score: dot));
        }
      }

      scores.sort((a, b) => b.score.compareTo(a.score));
      return scores
          .take(topK)
          .map((s) => (reference: _verseRefs![s.index], score: s.score))
          .toList();
    } catch (e) {
      debugPrint('Semantic vector search runtime error: $e');
      return [];
    }
  }
}
