import time
import numpy as np
import onnxruntime as ort

# Load vocabulary
with open('test_embeddings/vocab.txt', 'r', encoding='utf-8') as f:
    vocab = {line.strip(): i for i, line in enumerate(f)}

def simple_tokenize(text, max_len=64):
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

# Warmup inference
_ = get_embedding('warmup')

# Time a SINGLE real search query
query = 'walked on water'
t0 = time.perf_counter()
vec = get_embedding(query)
t1 = time.perf_counter()

elapsed_ms = (t1 - t0) * 1000
print(f'Single query "{query}" embedding time: {elapsed_ms:.2f} ms')
