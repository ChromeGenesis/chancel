import json, time, os
import numpy as np
import onnxruntime as ort

print("Starting Bible Vector Index Generation...")

# 1. Load Vocab
with open('test_embeddings/vocab.txt', 'r', encoding='utf-8') as f:
    vocab = {line.strip(): i for i, line in enumerate(f)}

def simple_tokenize(texts, max_len=64):
    batch_input_ids = []
    batch_attention_mask = []
    batch_token_type_ids = []

    for text in texts:
        words = text.lower().replace('.', ' . ').replace(',', ' , ').replace('?', ' ? ').replace('!', ' ! ').split()
        tokens = ['[CLS]']
        for w in words:
            tokens.append(w if w in vocab else '[UNK]')
        tokens.append('[SEP]')
        tokens = tokens[:max_len]
        
        input_ids = [vocab.get(t, 100) for t in tokens]
        attention_mask = [1] * len(input_ids)
        token_type_ids = [0] * len(input_ids)
        
        pad_len = max_len - len(input_ids)
        input_ids += [0] * pad_len
        attention_mask += [0] * pad_len
        token_type_ids += [0] * pad_len
        
        batch_input_ids.append(input_ids)
        batch_attention_mask.append(attention_mask)
        batch_token_type_ids.append(token_type_ids)
        
    return {
        'input_ids': np.array(batch_input_ids, dtype=np.int64),
        'attention_mask': np.array(batch_attention_mask, dtype=np.int64),
        'token_type_ids': np.array(batch_token_type_ids, dtype=np.int64)
    }

# 2. Init ONNX session
session_options = ort.SessionOptions()
session_options.intra_op_num_threads = 4
session = ort.InferenceSession('test_embeddings/model_quantized.onnx', sess_options=session_options, providers=['CPUExecutionProvider'])

# 3. Load all 31,102 verses from BSB
with open('assets/bible-bsb.json', 'r', encoding='utf-8') as f:
    bsb = json.load(f)

# Book metadata order (Genesis to Revelation)
kBibleBookNames = [
  "Genesis", "Exodus", "Leviticus", "Numbers", "Deuteronomy", "Joshua", "Judges", "Ruth",
  "1 Samuel", "2 Samuel", "1 Kings", "2 Kings", "1 Chronicles", "2 Chronicles", "Ezra",
  "Nehemiah", "Esther", "Job", "Psalms", "Proverbs", "Ecclesiastes", "Song of Solomon",
  "Isaiah", "Jeremiah", "Lamentations", "Ezekiel", "Daniel", "Hoseea", "Joel", "Amos",
  "Obadiah", "Jonah", "Micah", "Nahum", "Habakkuk", "Zephaniah", "Haggai", "Zechariah",
  "Malachi", "Matthew", "Mark", "Luke", "John", "Acts", "Romans", "1 Corinthians",
  "2 Corinthians", "Galatians", "Ephesians", "Philippians", "Colossians", "1 Thessalonians",
  "2 Thessalonians", "1 Timothy", "2 Timothy", "Titus", "Philemon", "Hebrews", "James",
  "1 Peter", "2 Peter", "1 John", "2 John", "3 John", "Jude", "Revelation"
]

all_verses = []
verse_refs = []

for b_idx, book in enumerate(bsb):
    book_name = book.get('name') or kBibleBookNames[b_idx]
    chapters = book['chapters']
    for c_idx, ch in enumerate(chapters):
        for v_idx, text in enumerate(ch):
            clean = text.replace('{', '').replace('}', '').strip()
            all_verses.append(clean)
            verse_refs.append(f"{book_name} {c_idx+1}:{v_idx+1}")

total_count = len(all_verses)
print(f"Total Bible verses to encode: {total_count}")

# 4. Batch encoding (batch size 64 for speed on CPU)
BATCH_SIZE = 64
all_embeddings = []
t0 = time.time()

for i in range(0, total_count, BATCH_SIZE):
    batch_texts = all_verses[i:i+BATCH_SIZE]
    inputs = simple_tokenize(batch_texts)
    outputs = session.run(None, inputs)
    token_embeddings = outputs[0]
    mask = inputs['attention_mask'][:, :, None]
    
    sum_embeddings = np.sum(token_embeddings * mask, axis=1)
    sum_mask = np.clip(mask.sum(axis=1), a_min=1e-9, a_max=None)
    vecs = sum_embeddings / sum_mask
    
    # L2 Normalize
    norms = np.linalg.norm(vecs, axis=1, keepdims=True)
    norms[norms == 0] = 1.0
    vecs_normalized = vecs / norms
    
    # Cast to float16 (half-precision) to cut file size in half (~24MB total)
    all_embeddings.append(vecs_normalized.astype(np.float16))
    
    if (i // BATCH_SIZE) % 50 == 0 or i + BATCH_SIZE >= total_count:
        progress = min(100.0, (i + len(batch_texts)) / total_count * 100)
        elapsed = time.time() - t0
        print(f"Progress: {progress:.1f}% ({i + len(batch_texts)}/{total_count}) - Elapsed: {elapsed:.1f}s")

final_matrix = np.vstack(all_embeddings)
print(f"Encoding complete! Final matrix shape: {final_matrix.shape}")

# 5. Save vector matrix and metadata index
os.makedirs('assets/data', exist_ok=True)

# Save binary vectors (float16: 31102 * 384 * 2 bytes = 23.8 MB)
final_matrix.tofile('assets/data/bible_vectors.bin')
print(f"Saved binary vectors to assets/data/bible_vectors.bin ({os.path.getsize('assets/data/bible_vectors.bin')} bytes)")

# Save reference index mapping
with open('assets/data/bible_refs.json', 'w', encoding='utf-8') as f:
    json.dump(verse_refs, f)
print("Saved reference index to assets/data/bible_refs.json")
print("Done!")
