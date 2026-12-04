# Fine-tune the embedder on Colab

Trains the embedder on paraphrase pairs mined from the bundled translations, so
it learns natural phrasing ↔ KJV ("God told Paul he was persecuting him" ≈
"why persecutest thou me?").

**Licensing:** only fine-tune on text you have the rights to use. KJV and ASV
are public domain; NIV, NLT, MSG, NKJV, AMP, BSB and ESV are licensed and must
not be mined into a shipped model without permission from their publishers.
The recommended pair list below is a historical experiment note, not a grant
of rights — use public-domain sources for any model you distribute.

**Upload** to `/content/bibles/`: `bible-kjv.json` (required, the corpus) +
any others. Recommended: `kjv + niv + nlt + msg + nkjv` (~122k pairs,
20.5 MB) — NKJV (or the tiny `bible_refs.json`) defines the canonical
31,102-verse order the bin must match; all 8 = 205k pairs.

**Outputs** (zip from Cell 9): `model_quantized.onnx` (int8, opset 11, exact
app I/O) + `bible_vectors.bin` (fp16 LE, 31102×384, L2-normalized, refs order
= exactly 23,886,336 bytes). `vocab.txt` stays unchanged.

**Contract:** the app mean-pools + L2-normalizes itself, truncates at 64
tokens, and does NOT prefix — gte-small was trained without a retrieval
instruction, and the bge-style prefix measurably hurt ranking (A/B on 45
probes: 28/45 no prefix vs 24/45 with). Train anchors and passages alike
WITHOUT a prefix.

## Cell 0 — install

```python
!pip install -q sentence-transformers onnx onnxruntime
import torch, numpy as np, json, re, zipfile, os
print('torch', torch.__version__, '| cuda:', torch.cuda.is_available())
```

## Cell 1 — detect uploads

```python
os.makedirs('/content/bibles', exist_ok=True)
ALL = ['kjv','niv','nlt','amp','msg','nkjv','bsb','asv']
FILES = [f for f in ALL if os.path.exists(f'/content/bibles/bible-{f}.json')]
assert 'kjv' in FILES, 'bible-kjv.json is required'
print('using:', FILES)
```

## Cell 2 — corpus + pairs

```python
def norm(name):
    return re.sub(r'\bIII(?=[ ])', '3', re.sub(r'\bII(?=[ ])', '2', re.sub(r'\bI(?=[ ])', '1', name)))

def load(f):
    d = json.load(open(f'/content/bibles/bible-{f}.json', encoding='utf-8'))
    return {(norm(b['name']), ci, vi): v for b in d for ci, ch in enumerate(b['chapters'], 1) for vi, v in enumerate(ch, 1)}

data = {f: load(f) for f in FILES}

# Canonical 31,102-verse order — from bible_refs.json if uploaded, else NKJV
# (its structure matches the shipped bible_refs.json exactly).
if os.path.exists('/content/bibles/bible_refs.json'):
    refs = json.load(open('/content/bibles/bible_refs.json', encoding='utf-8'))
else:
    assert 'nkjv' in FILES, 'upload bible-nkjv.json (defines the 31,102-verse order) or bible_refs.json'
    nkjv = json.load(open('/content/bibles/bible-nkjv.json', encoding='utf-8'))
    refs = [f"{b['name']} {ci}:{vi}" for b in nkjv for ci, ch in enumerate(b['chapters'], 1) for vi, v in enumerate(ch, 1)]

# Corpus text: KJV in refs order, NKJV fallback for the ~6 verses KJV lacks.
corpus = []
for r in refs:
    m = re.match(r'^(.*?) (\d+):(\d+)$', r)
    key = (m.group(1), int(m.group(2)), int(m.group(3)))
    corpus.append(data['kjv'].get(key) or data['nkjv'].get(key, ''))
assert len(corpus) == 31102

# Pairs: (paraphrase, KJV verse) — ~30k per extra translation. No prefix:
# the deployed gte-small model embeds queries and passages identically.
def clean(t): return ' '.join(re.sub(r'[^\w\s]', ' ', t.lower()).split())

pairs = []
for r, kjv in zip(refs, corpus):
    m = re.match(r'^(.*?) (\d+):(\d+)$', r)
    key = (m.group(1), int(m.group(2)), int(m.group(3)))
    ckjv = clean(kjv)
    for f in FILES[1:]:
        var = data[f].get(key)
        if var:
            cvar = clean(var)
            if cvar and cvar != ckjv:
                pairs.append((cvar, kjv))

seen, uniq = set(), []
for a, p in pairs:
    if (a, p) not in seen:
        seen.add((a, p)); uniq.append((a, p))
pairs = uniq
print('pairs:', len(pairs))
```

## Cell 3 — base model

`gte-small` matches the deployed app model (same vocab as the old MiniLM).
`max_seq_length = 64` mirrors the app's truncation.

```python
from sentence_transformers import SentenceTransformer
model = SentenceTransformer('thenlper/gte-small')
model.max_seq_length = 64
```

## Cell 4 — fine-tune

MultipleNegativesRankingLoss: each paraphrase is matched against its KJV
verse with the rest of the batch as negatives. ~3,200 steps ≈ 15–30 min on
a free T4. Re-run for epoch 2 if eval is close but not there.

```python
from torch.utils.data import DataLoader
from sentence_transformers import InputExample, losses

examples = [InputExample(texts=[a, p]) for a, p in pairs]
loader = DataLoader(examples, batch_size=64, shuffle=True)
loss = losses.MultipleNegativesRankingLoss(model)

model.fit(train_objectives=[(loader, loss)], epochs=1, warmup_steps=500,
          optimizer_params={'lr': 2e-5}, output_path='/content/fine_tuned_model')
```

## Cell 5 — evaluate (base vs fine-tuned)

```python
base = SentenceTransformer('thenlper/gte-small')
ft   = SentenceTransformer('/content/fine_tuned_model')
for m in (base, ft): m.max_seq_length = 64

def embed_corpus(m):
    return m.encode([clean(v) for v in corpus], batch_size=128,
                    normalize_embeddings=True, show_progress_bar=True).astype(np.float32)

def rank_golds(m, verse_embs, query, golds):
    v = m.encode(clean(query), normalize_embeddings=True)  # no prefix — like the app
    order = np.argsort(-(verse_embs @ v))
    return {g: int(np.where(order == refs.index(g))[0][0]) + 1 for g in golds if g in refs}

probes = [
    ('god told paul he was persecuting him', ['Acts 9:4','Acts 22:8','Acts 26:14']),
    ('why are you persecuting me',            ['Acts 9:4']),
    ('paul persecuting christians',           ['Acts 8:3','Acts 9:1','Acts 22:4','Galatians 1:13','Philippians 3:6']),
    ('he walked on water',                    ['Matthew 14:29']),
    ('the lord is my shepherd',               ['Psalms 23:1']),
    ('david killed goliath',                  ['1 Samuel 17:50']),
    ('for god so loved the world',            ['John 3:16']),
    ('feeding the five thousand',             ['Matthew 14:20']),
    ('faith hope and love',                   ['1 Corinthians 13:13']),
]

for m, name in [(base, 'base'), (ft, 'fine-tuned')]:
    embs = embed_corpus(m)
    print(f'--- {name} (best gold rank; >10 = miss) ---')
    for q, golds in probes:
        r = min(rank_golds(m, embs, q, golds).values(), default='—')
        print(f'{q:34s} {r}')
```

If a near-verbatim query (e.g. "for god so loved the world") ranks >10 here,
check that no prefix is being applied anywhere — gte-small is trained
without one and the app never adds it.

## Cell 6 — export ONNX

Model is on GPU but inputs are CPU → the new exporter dies with "found two
different devices cuda:0, cpu". Fix: `.to('cpu')` + `dynamo=False` (classic
exporter honors opset 11).

```python
import torch
import torch.nn as nn
from sentence_transformers import SentenceTransformer

ft = SentenceTransformer('/content/fine_tuned_model')
ft.max_seq_length = 64
bert = ft[0].auto_model.eval().to('cpu')

class Wrapper(nn.Module):
    def __init__(self, bert):
        super().__init__()
        self.bert = bert
    def forward(self, input_ids, attention_mask, token_type_ids):
        return self.bert(input_ids=input_ids, attention_mask=attention_mask,
                         token_type_ids=token_type_ids).last_hidden_state

dummy = ft[0].tokenizer('test', return_tensors='pt')  # CPU tensors

with torch.no_grad():
    torch.onnx.export(Wrapper(bert), (dummy['input_ids'], dummy['attention_mask'],
                                      dummy['token_type_ids']),
        'model.onnx',
        input_names=['input_ids', 'attention_mask', 'token_type_ids'],
        output_names=['last_hidden_state'],
        dynamic_axes={'input_ids':{0:'batch',1:'sequence'},
                      'attention_mask':{0:'batch',1:'sequence'},
                      'token_type_ids':{0:'batch',1:'sequence'},
                      'last_hidden_state':{0:'batch',1:'sequence'}},
        opset_version=11, dynamo=False)
print('exported model.onnx')
```

If `dynamo=False` errors on a future torch, drop it (opset 18 is fine too).

## Cell 7 — quantize + verify

```python
from onnxruntime.quantization import quantize_dynamic, QuantType
quantize_dynamic('model.onnx', 'model_quantized.onnx', weight_type=QuantType.QUInt8)

import onnx
m = onnx.load('model_quantized.onnx')
print('opset:', [(o.domain, o.version) for o in m.opset_import])
for i in m.graph.input:
    print('IN ', i.name)
for o in m.graph.output:
    print('OUT', o.name)
# expect: opset 11, input_ids/attention_mask/token_type_ids → last_hidden_state
```

## Cell 8 — regenerate bible_vectors.bin

Sanity-check the bin against the model BEFORE writing (a corrupted bin from a
bad embed cell shipped once — this catches it): the model's own embedding of
a known verse must rank that verse #1 inside the new bin.

```python
embs = embed_corpus(ft)
assert embs.shape == (31102, 384), embs.shape

# Self-check: model's own verse embeddings must find themselves in the bin.
for text, ref in [('The LORD is my shepherd; I shall not want.', 'Psalms 23:1'),
                  ('For God so loved the world, that he gave his only begotten Son,', 'John 3:16')]:
    v = ft.encode(clean(text), normalize_embeddings=True)
    rank = int(np.where(np.argsort(-(embs @ v)) == refs.index(ref))[0][0]) + 1
    print(f'self-check {ref}: rank {rank}')
    assert rank <= 5, f'bin does not match the model — {ref} at rank {rank}'

open('bible_vectors.bin', 'wb').write(embs.astype(np.float16).tobytes())
print('bytes:', os.path.getsize('bible_vectors.bin'))  # 23886336
```

## Cell 9 — download

```python
from google.colab import files
import zipfile
with zipfile.ZipFile('chancel-embedder.zip', 'w') as z:
    z.write('model_quantized.onnx')
    z.write('bible_vectors.bin')
files.download('chancel-embedder.zip')
```

## Back in the app

1. Replace `assets/data/model_quantized.onnx` + `assets/data/bible_vectors.bin`
   (backup first — `.freebuff/backup/` and git have the originals).
2. `vocab.txt` / `bible_refs.json` unchanged. Rebuild, test the Paul queries.
3. If speech citations go quiet, scores shifted — lower the 0.48/0.52 semantic
   minimums in `lib/services/bible_engine_search.dart`.
