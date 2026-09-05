part of 'bible_engine.dart';

/// Owns the on-device semantic vector search runtime (ONNX embeddings).
///
/// All heavy compute — model inference AND the 31k-verse dot-product scoring —
/// runs in a dedicated background isolate ([_vectorSearchWorkerEntry]) so live
/// speech detection never blocks the UI thread. Tokenization (cheap) stays on
/// the caller's thread; the worker returns the top-K (index → score) matches.
/// If the isolate cannot be spawned or the worker dies, the semantic tier is
/// simply skipped (the topic and keyword tiers still answer the query).
class _BibleVectorSearch {
  // Semantic Vector Search Runtime
  static OrtSession? _ortSession;
  static bool _isVectorEngineLoaded = false;
  static bool _isLoadingVectors = false;
  static bool get isLoaded => _isVectorEngineLoaded;

  // Raw vocab/refs strings, loaded on the UI isolate but parsed inside the
  // worker init (shipped via the init message below).
  static String? _vocabRaw;
  static String? _refsRaw;

  // Background worker isolate: owns copies of the vocab, verse vectors and
  // refs plus a handle to the shared native ONNX session (a process-wide
  // pointer, so [OrtSession.fromAddress] in the worker wraps the same model).
  static SendPort? _workerPort;
  static bool _workerReady = false;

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

      // 3-4. Load the vocab text and verse-reference JSON as raw strings.
      //    Parsing the 30k-entry vocab map and the 512 KB refs JSON used to
      //    run here on the UI isolate at mic start; the raw strings are now
      //    shipped to the worker, which parses them during init.
      _vocabRaw = await rootBundle.loadString(AppAssets.onnxVocab);
      _refsRaw = await rootBundle.loadString(AppAssets.bibleRefsJson);

      // 5. Load Binary Vectors — kept as raw float16 bytes; the float16 →
      //    float32 expansion (~12M elements) runs inside the worker isolate
      //    so the main isolate never does it or holds the 48MB result.
      final vectorBytes = await rootBundle.load(AppAssets.bibleVectorsBin);
      final rawVectors = vectorBytes.buffer.asUint8List(
        vectorBytes.offsetInBytes,
        vectorBytes.lengthInBytes,
      );
      _isVectorEngineLoaded = true;

      // 6. Spawn the background worker so inference + scoring never block the
      //    UI thread. A failure here only disables the semantic tier (topic +
      //    keyword tiers still answer the query), so it must never surface to
      //    the caller.
      unawaited(_spawnWorker(TransferableTypedData.fromList([rawVectors])));
    } catch (e) {
      Logger.info('Vector Engine loading info/fallback: $e');
    } finally {
      _isLoadingVectors = false;
    }
  }

  /// Spawns the worker isolate and ships it the model handle + index data.
  /// [vectorTransfer] wraps the float16 vector index; a transferable moves its
  /// underlying buffer to the worker without the deep copy a normal
  /// SendPort.send would make, and the worker expands it to float32 so the
  /// heavy loop and the resulting buffer stay off the UI thread entirely.
  static Future<void> _spawnWorker(TransferableTypedData vectorTransfer) async {
    try {
      final receivePort = ReceivePort();
      await Isolate.spawn(_vectorSearchWorkerEntry, receivePort.sendPort);

      final workerPort = await receivePort.first.timeout(
        const Duration(seconds: 10),
      );
      if (workerPort is! SendPort) {
        receivePort.close();
        return;
      }
      _workerPort = workerPort;
      workerPort.send({
        'type': 'init',
        'session': _ortSession!.address,
        'vocabRaw': _vocabRaw,
        'vectorsRaw': vectorTransfer,
        'refsRaw': _refsRaw,
        'dim': 384,
        'maxLen': 64,
      });
      // The transferable is consumed on materialize, so the main isolate has
      // no copy to hold and nothing else reads this buffer. (There is no sync
      // fallback: an unready worker just skips the semantic tier.)
      _workerReady =
          await receivePort.first.timeout(const Duration(seconds: 15)) ==
          'ready';
      receivePort.close();
      if (!_workerReady) {
        Logger.warning('Vector worker: init did not complete');
      }
    } catch (e) {
      Logger.warning('Vector worker spawn error (using sync fallback): $e');
      _workerPort = null;
    }
  }

  /// Worker isolate entry point. Owns the heavy runtime data (transferred
  /// once at init) and answers 'search' requests with top-K match maps.
  static void _vectorSearchWorkerEntry(SendPort mainSendPort) {
    final replyPort = ReceivePort();
    mainSendPort.send(replyPort.sendPort);

    OrtSession? session;
    Map<String, int>? vocab;
    Float32List? vectors;
    List<String>? refs;
    var dim = 384;
    var maxLen = 64;
    var ready = false;

    replyPort.listen((dynamic message) {
      if (message is! Map) return;
      try {
        final type = message['type'];
        if (type == 'init') {
          session = OrtSession.fromAddress(message['session'] as int);
          // Parse the vocab + refs here in the worker — the main isolate no
          // longer builds the 30k-entry map or decodes the 512 KB refs JSON.
          final vocabRaw = message['vocabRaw'] as String;
          vocab = {};
          final lines = vocabRaw.split('\n');
          for (int i = 0; i < lines.length; i++) {
            final line = lines[i].trim();
            if (line.isNotEmpty) vocab![line] = i;
          }
          vectors = _expandHalfFloats(
            (message['vectorsRaw'] as TransferableTypedData)
                .materialize()
                .asUint8List(),
          );
          refs = (json.decode(message['refsRaw'] as String) as List)
              .map((e) => e.toString())
              .toList();
          dim = message['dim'] as int;
          maxLen = message['maxLen'] as int;
          ready = true;
          mainSendPort.send('ready');
        } else if (type == 'search' && ready) {
          final replyTo = message['replyTo'] as SendPort;
          replyTo.send(
            _runSearchFromQueryInWorker(
              session!,
              vocab!,
              vectors!,
              refs!,
              message['query'] as String,
              message['topK'] as int,
              message['minScore'] as double,
              dim,
              maxLen,
            ),
          );
        }
      } catch (e) {
        Logger.error('Vector worker error: $e');
      }
    });
  }

  /// Tokenizes [query] in the worker isolate (WordPiece + the '[UNK]'
  /// significant-word guard) and runs inference + scoring. Returns top-K
  /// matches as an insertion-ordered {reference → cosine} map; an empty map
  /// means the query produced no trustworthy embedding (e.g. '[UNK]' guard).
  static Map<String, double> _runSearchFromQueryInWorker(
    OrtSession session,
    Map<String, int> vocab,
    Float32List vectors,
    List<String> refs,
    String query,
    int topK,
    double minScore,
    int dim,
    int maxLen,
  ) {
    final clean = query
        .toLowerCase()
        .replaceAll(RegExp(r'[\p{P}]+', unicode: true), ' ')
        .trim();
    final words = clean
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();

    // Guard: words that can't be split into known subwords collapse the
    // query embedding to '[UNK]' noise, so the model can't tell "queen of
    // Sheba" from any other royal person and ranks unrelated verses (e.g.
    // the "king of X" list in Joshua 12) above real keyword matches. Only
    // trust the embedding when every significant word tokenizes cleanly.
    final significantWords = words.where(
      (w) => w.length > 2 && !_kStopWords.contains(w),
    );
    if (significantWords.any(
      (w) => _wordPieceTokens(w, vocab).contains('[UNK]'),
    )) {
      return {};
    }

    final tokens = ['[CLS]'];
    for (final w in words) {
      tokens.addAll(_wordPieceTokens(w, vocab));
    }
    tokens.add('[SEP]');
    final tokenCount = math.min(tokens.length, maxLen);

    final inputIds = Int64List(maxLen);
    final attentionMask = Int64List(maxLen);
    final tokenTypeIds = Int64List(maxLen);

    for (int i = 0; i < maxLen; i++) {
      if (i < tokens.length) {
        inputIds[i] = vocab[tokens[i]] ?? 100;
        attentionMask[i] = 1;
      } else {
        inputIds[i] = 0;
        attentionMask[i] = 0;
      }
      tokenTypeIds[i] = 0;
    }

    final indexMatches = _runSearchInWorker(
      session,
      vocab,
      vectors,
      refs,
      inputIds,
      attentionMask,
      tokenTypeIds,
      tokenCount,
      topK,
      minScore,
      dim,
      maxLen,
    );
    final result = <String, double>{};
    for (final e in indexMatches.entries) {
      result[refs[e.key]] = e.value;
    }
    return result;
  }

  /// Runs inference + mean-pooling + normalization + full-corpus scoring in
  /// the worker isolate. Returns top-K matches as an insertion-ordered
  /// {verse index → cosine} map (insertion order = ranking order).
  static Map<int, double> _runSearchInWorker(
    OrtSession session,
    Map<String, int> vocab,
    Float32List vectors,
    List<String> refs,
    Int64List inputIds,
    Int64List attentionMask,
    Int64List tokenTypeIds,
    int tokenCount,
    int topK,
    double minScore,
    int dim,
    int maxLen,
  ) {
    final inputOrt = OrtValueTensor.createTensorWithDataList(inputIds, [
      1,
      maxLen,
    ]);
    final maskOrt = OrtValueTensor.createTensorWithDataList(attentionMask, [
      1,
      maxLen,
    ]);
    final typeOrt = OrtValueTensor.createTensorWithDataList(tokenTypeIds, [
      1,
      maxLen,
    ]);
    final runOptions = OrtRunOptions();

    final outputs = session.run(runOptions, {
      'input_ids': inputOrt,
      'attention_mask': maskOrt,
      'token_type_ids': typeOrt,
    });

    inputOrt.release();
    maskOrt.release();
    typeOrt.release();
    runOptions.release();

    if (outputs.isEmpty) return {};

    final output = outputs[0];
    if (output is! OrtValueTensor) return {};

    // Read the [1, maxLen, dim] float tensor as a flat buffer via
    // GetTensorMutableData. The plugin's `value` getter boxes all ~25k
    // elements into growable nested List<num>s per inference — the flat view
    // allocates nothing beyond the qVec we already need.
    final dataPtrPtr = calloc<ffi.Pointer<ffi.Void>>();
    Float32List floats;
    try {
      final statusPtr = OrtEnv.instance.ortApiPtr.ref.GetTensorMutableData
          .asFunction<
            bg.OrtStatusPtr Function(
              ffi.Pointer<bg.OrtValue>,
              ffi.Pointer<ffi.Pointer<ffi.Void>>,
            )
          >()(output.ptr, dataPtrPtr);
      OrtStatus.checkOrtStatus(statusPtr);
      floats = dataPtrPtr.value.cast<ffi.Float>().asTypedList(maxLen * dim);
    } finally {
      calloc.free(dataPtrPtr);
    }

    // Mean Pooling over non-padded tokens
    final qVec = Float32List(dim);
    for (int t = 0; t < tokenCount && t < maxLen; t++) {
      final tokenOffset = t * dim;
      for (int d = 0; d < dim; d++) {
        qVec[d] += floats[tokenOffset + d];
      }
    }
    if (tokenCount > 0) {
      for (int d = 0; d < dim; d++) {
        qVec[d] /= tokenCount;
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

    // Dot Product Against Precomputed 31,102 Verses
    final totalVerses = refs.length;
    final scores = <({int index, double score})>[];

    for (int i = 0; i < totalVerses; i++) {
      final offset = i * dim;
      double dot = 0.0;
      for (int d = 0; d < dim; d++) {
        dot += vectors[offset + d] * qVec[d];
      }
      if (dot >= minScore) {
        scores.add((index: i, score: dot));
      }
    }

    scores.sort((a, b) => b.score.compareTo(a.score));
    final result = <int, double>{};
    for (final s in scores.take(topK)) {
      result[s.index] = s.score;
    }
    return result;
  }

  /// Greedy WordPiece tokenization matching the model's BERT-style vocab:
  /// the whole word first, then the longest `##`-prefixed subwords. Returns
  /// a single '[UNK]' token when the word can't be split into known pieces.
  static List<String> _wordPieceTokens(String word, Map<String, int> vocab) {
    final tokens = <String>[];
    var start = 0;
    while (start < word.length) {
      var end = word.length;
      String? best;
      while (end > start) {
        final piece = start == 0
            ? word.substring(start, end)
            : '##${word.substring(start, end)}';
        if (vocab.containsKey(piece)) {
          best = piece;
          break;
        }
        end--;
      }
      if (best == null) return const ['[UNK]'];
      tokens.add(best);
      start = end;
    }
    return tokens;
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

  /// Expands a little-endian float16 buffer to float32. Runs inside the
  /// worker isolate at init so the ~12M-element loop never executes on (or
  /// holds its result in) the main isolate.
  static Float32List _expandHalfFloats(Uint8List raw) {
    final byteData = ByteData.sublistView(raw);
    final totalElements = raw.lengthInBytes ~/ 2;
    final f32 = Float32List(totalElements);
    for (int i = 0; i < totalElements; i++) {
      f32[i] = _halfToFloat(byteData.getUint16(i * 2, Endian.little));
    }
    return f32;
  }

  /// Runs on-device embedding inference for a query and returns top matching
  /// verse references together with their cosine similarity scores.
  ///
  /// Tokenization, inference and the full-corpus scoring all run in the
  /// background worker isolate — the caller only ships the raw query text.
  static Future<List<({String reference, double score})>> searchSemanticVectors(
    String query, {
    int topK = 5,
    double minScore = 0.45,
  }) async {
    await ensureVectorEngineLoaded();
    if (!_isVectorEngineLoaded || _ortSession == null) {
      return [];
    }

    // Only run semantic search when the worker isolate is up. If it's still
    // initializing (or failed to spawn), skip it rather than running
    // inference on the UI thread — that sync fallback is what made typing
    // stutter. The topic and keyword tiers still answer the query.
    if (!_workerReady || _workerPort == null) {
      return [];
    }

    try {
      // gte-small needs NO retrieval instruction — unlike bge-small it was
      // trained without one, and adding it measurably hurt ranking (A/B on
      // 45 probes: no prefix wins 28/45 vs 24/45 with prefix). Passages are
      // embedded without a prefix, matching the shipped bible_vectors.bin.
      final replyPort = ReceivePort();
      _workerPort!.send({
        'type': 'search',
        'query': query,
        'topK': topK,
        'minScore': minScore,
        'replyTo': replyPort.sendPort,
      });
      final dynamic reply = await replyPort.first.timeout(
        const Duration(seconds: 15),
      );
      replyPort.close();
      if (reply is Map) {
        final matches = reply.cast<String, double>();
        return matches.entries
            .map((e) => (reference: e.key, score: e.value))
            .toList();
      }
    } catch (e) {
      Logger.error('Semantic vector search runtime error: $e');
    }
    return [];
  }
}
