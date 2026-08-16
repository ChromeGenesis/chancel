import json, time, os
import numpy as np
import onnxruntime as ort

with open('test_embeddings/vocab.txt', 'r', encoding='utf-8') as f:
    vocab = {line.strip(): i for i, line in enumerate(f)}

def simple_tokenize(text, max_len=64):
    tokens = ['[CLS]']
    words = text.lower().replace('.', ' . ').replace(',', ' , ').replace('?', ' ? ').replace('!', ' ! ').split()
    for w in words:
        if w in vocab:
            tokens.append(w)
        else:
            sub = ''
            for char in w:
                sub += char
            if sub in vocab:
                tokens.append(sub)
            else:
                tokens.append('[UNK]')
    tokens.append('[SEP]')
    tokens = tokens[:max_len]
    
    input_ids = [vocab.get(t, vocab.get('[UNK]', 100)) for t in tokens]
    attention_mask = [1] * len(input_ids)
    token_type_ids = [0] * len(input_ids)
    
    pad_len = max_len - len(input_ids)
    input_ids += [0] * pad_len
    attention_mask += [0] * pad_len
    token_type_ids += [0] * pad_len
    
    return {
        'input_ids': np.array([input_ids], dtype=np.int64),
        'attention_mask': np.array([attention_mask], dtype=np.int64),
        'token_type_ids': np.array([token_type_ids], dtype=np.int64)
    }

session = ort.InferenceSession('test_embeddings/model_quantized.onnx', providers=['CPUExecutionProvider'])

def get_embedding(text):
    inputs = simple_tokenize(text)
    outputs = session.run(None, inputs)
    token_embeddings = outputs[0]
    mask = inputs['attention_mask'][:, :, None]
    sum_embeddings = np.sum(token_embeddings * mask, axis=1)
    sum_mask = np.clip(mask.sum(axis=1), a_min=1e-9, a_max=None)
    vec = (sum_embeddings / sum_mask)[0]
    norm = np.linalg.norm(vec)
    return vec / norm if norm > 0 else vec

with open('assets/bible-kjv.json', 'r', encoding='utf-8') as f:
    kjv = json.load(f)

test_verses = []
for book_idx in [39, 40, 41, 42]: # Gospels
    b = kjv[book_idx]
    bname = ['Matthew', 'Mark', 'Luke', 'John'][book_idx - 39]
    for c_idx, ch in enumerate(b['chapters']):
        for v_idx, vtext in enumerate(ch):
            test_verses.append({
                'ref': f'{bname} {c_idx+1}:{v_idx+1}',
                'text': vtext
            })

print(f'Embedding {len(test_verses)} Gospel verses...')
t0 = time.time()
verse_vectors = []
for v in test_verses:
    verse_vectors.append(get_embedding(v['text']))
verse_matrix = np.array(verse_vectors)
print(f'Done in {time.time() - t0:.2f}s')

def search(query, top_k=5):
    t_start = time.time()
    q_vec = get_embedding(query)
    scores = np.dot(verse_matrix, q_vec)
    top_indices = np.argsort(scores)[::-1][:top_k]
    duration_ms = (time.time() - t_start) * 1000
    print(f'\n=== Query: "{query}" ({duration_ms:.1f}ms) ===')
    for idx in top_indices:
        v = test_verses[idx]
        print(f'[{scores[idx]:.3f}] {v["ref"]}: {v["text"]}')

search('walked on water')
search('calmed the raging storm and sea')
search('feeding five thousand people with bread and fish')
search('parable of the lost son who returned home')
search('give to caesar what is caesar')
