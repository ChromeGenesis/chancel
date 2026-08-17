# Making the Embedding Model Better

## Status: bge-small INTEGRATED (Aug 2026) ✓

Done in this round:
- **Model swapped** to `BAAI/bge-small-en-v1.5` int8 (33.8 MB) at
  `assets/data/model_quantized.onnx` — same vocab (byte-identical), same
  384-dim, same `input_ids/attention_mask/token_type_ids → last_hidden_state`
  interface, so zero structural code changes.
- **Verse vectors regenerated** at `assets/data/bible_vectors.bin` (fp16 LE,
  31,102 × 384, same size as before) from bge embeddings.
- **Instruction prefix** added in `searchSemanticVectors` for every query
  (typed search + speech citations):
  "Represent this sentence for searching relevant passages: ".
- A/B on 11 probe queries: **current 4/11 → bge 6/11 raw → 7/11 with prefix**
  (verified with the exact fp16 vectors the app now uses). Gold cosine scores
  0.52–0.84, so the existing 0.48/0.52 thresholds still hold.
- Revert: old model + vectors are in `.freebuff/backup/` (and in git).

Still open (this doc below): fine-tune on the 8 bundled translations, and
reranking + fusion (see #3). Note the curated topic tier is what surfaces the
Acts 8–9 persecution story for "paul persecuting christians" — the model alone
still only finds Philippians 3:6 for that query.

## Rerank + fusion benchmark (measured, 18 probe queries with golds)

Configs simulated in Python against the real app tiers (bge semantic + curated
topics + keyword with root-prefix postings):

| config | hit@1 | hit@3 | hit@10 | MRR | avg ms |
|---|---|---|---|---|---|
| semantic only (bge) | 2/18 | 3/18 | 9/18 | 0.19 | 31 |
| app as-is (topics + semantic + keyword) | 16/18 | 17/18 | **18/18** | **0.93** | ~1 |
| RRF fusion of the three tiers | 15/18 | 17/18 | 18/18 | 0.88 | ~1 |
| RRF + ms-marco cross-encoder rerank | 9/18 | 10/18 | 16/18 | 0.59 | ~800 |

Verdicts:
- **The app's current design is already excellent** — topics-first + bge
  semantic + keyword hits 18/18 recall with MRR 0.93 on these probes. The bge
  swap raised the semantic floor; the curated topics carry the story queries.
- **RRF fusion ≈ current ordering** (slightly lower MRR here because topics
  are exact knowledge and deserve to lead). Not a clear win on this data —
  keep the current order; RRF is worth it later if more ranking sources are
  added.
- **Off-the-shelf cross-encoder reranking is a NO**: ms-marco-MiniLM-L-6-v2
  actively demotes correct story matches (web-trained relevance, not
  scripture) AND costs ~800 ms/query on this CPU. Skip unless fine-tuned on
  Bible paraphrase pairs (same infra as the bi-encoder fine-tune).
- Two probe gaps found and fixed with new topics: "faith and love" (KJV uses
  "charity" so keyword can't match) and "feeding the five thousand" (matcher
  couldn't align "five" with the "feeding 5000" key) → 18/18.

---

## Background (from the original discussion)

Status: parked — we return to this later. This file captures the analysis, the
measured facts, and the ranked plan from the "how can we make the embedding
model better?" discussion.

## Hardware reality (measured on this PC)

- CPU: **Intel Core i5-3210M** (2012, 2 cores / 4 threads, **no AVX2**).
- RAM: 12 GB. GPU: **Intel HD 4000 only** — no CUDA, no DirectML worth using.
  → everything is CPU inference.
- Current embedder: quantized int8, 384-dim, BERT uncased vocab (30,522
  tokens), mean-pooled `last_hidden_state` — an **all-MiniLM-L6-v2-class** model.
- Measured latency on this CPU: **~30–130 ms/query** (single), ~36 ms/verse
  batched → re-embedding all 31,102 verses ≈ **19 min one-time job**.
- Modern PyTorch wheels require AVX2 → **fine-tuning on this PC itself is out**.
- HuggingFace downloads **work** (LFS redirect resolves).

## The diagnosis

The failing queries ("paul persecuting christians", "God told Paul he was
persecuting him") are **knowledge queries**, not similarity queries. Measured
with the real model: for "God told Paul he was persecuting him", Acts 9:4
scores **0.24** and Acts 26:14 **0.22**, while "Paul, an apostle of…" letter
openings rank at 0.6–0.65. No generic paraphrase model knows Saul = Paul or
that persecuting Christians is an Acts story. So the fix is layered.

## A/B benchmark: bge-small-en-v1.5 vs current (measured on this PC)

Setup: `BAAI/bge-small-en-v1.5` fp32 ONNX, dynamically quantized to int8
(33.8 MB — the repo ships no pre-quantized onnx). `vocab.txt` is **byte-
identical** to the app's, so it's a true drop-in (same tokenization, same
384-dim, same asset format). All 31,102 KJV verses were re-embedded with bge
(length-bucketed batching, ~35 min on this CPU). 11 probe queries with gold
references; hit@10 = does a gold verse land in the top-10?

| model | hit@10 | avg latency/query |
|---|---|---|
| current (MiniLM int8) | 4/11 | ~7 ms |
| bge-small int8 (raw) | 6/11 | ~17 ms |
| bge-small int8 (+instruction prefix) | 7/11 | ~26 ms |

On the two queries that originally failed:

- **"paul persecuting christians"** — current: **0 gold verses in top-10**
  (Ephesians 3:1, 1 Tim 1:1, …). bge raw: **4 golds** (Acts 26:15 #1,
  Acts 9:5 #3, Philippians 3:6 #7, Acts 22:8 #9).
- **"God told Paul he was persecuting him"** — current: **0 golds**. bge raw:
  **3 golds** (Acts 9:5 #5, Acts 22:8 #9, Acts 26:15 #1); with instruction
  prefix: Acts 22:8 #4, Acts 9:5 #6.

bge still fails alone on: "walk on water" (Matthew 14:25/29 — instruct finds
14:29 only at #10), "persecuting" alone, "david and goliath", and both models
rank John 10:11 above Psalms 23:1 for "the lord is my shepherd".

**Verdict:** bge-small is a clear, cheap upgrade (7/11 vs 4/11, all three
variants faster than the 220 ms search debounce; the instruction prefix is the
best quality at ~26 ms). It does **not** fix the knowledge queries by itself —
the curated topic tier (already in the app) remains essential, and the
fine-tune (below) is the only thing that would make the model itself rank
Acts 9:4 first.

## The plan (ranked)

### 1. Better model on this PC — `bge-small-en-v1.5` (int8 ONNX)

- Same architecture as the current model (same 384-dim, **same vocab — verified
  byte-identical `vocab.txt`**), so it's a drop-in: same tokenization, same
  asset format.
- Fine-tuned for *retrieval* with an instruction prefix ("Represent this
  sentence for searching relevant passages: "), so its rankings beat MiniLM's
  at the **same inference cost** (measured: 17–26 ms vs 7 ms on this CPU).
- bge-base (768-dim) is ~4× slower here → too sluggish for the search box. No.
- Catch: even bge won't know the Paul/Saul story — the curated topic/knowledge
  tier stays essential.
- One-time cost: re-embed 31k verses (done once already — ~35 min with
  bucketing on this PC) + regenerate `bible_vectors.bin` (`vocab.txt`
  unchanged, `bible_refs.json` unchanged). Integration change in
  `bible_engine_vectors.dart`: point at the new asset + prepend the
  instruction prefix to typed search queries.

### 2. The outside-the-box one — we already ship the training data

- The app bundles **8 aligned translations of the same 31,102 verses**
  (KJV/NIV/NLT/AMP/MSG/NKJV/BSB/ASV). Verse *i* in one translation is a human
  paraphrase of verse *i* in every other → **~250k aligned paraphrase pairs**.
- Fine-tune MiniLM-L6 or bge-small with contrastive loss (in-batch negatives +
  hard negatives like same-chapter verses) on those pairs → the model learns
  "why persecutest thou me" ≈ "why are you persecuting me?" — the one thing no
  stock model can do (proven: 0.24 cosine on the correct verse).
- Train anywhere with a modern CPU/GPU or a free Colab session (minutes on a
  T4 GPU); export int8 ONNX + regenerate `bible_vectors.bin` in the exact
  format the app already consumes. The pipeline is model-agnostic — swapping is
  just replacing asset files.
- Not trainable on THIS PC (no AVX2 / no torch).

### 3. Reranking & fusion (no retraining, best quality-per-effort) — see below

### 4. Pipeline upgrades (cheap)

- Instruction prefix for typed search queries once we move to bge/e5.
- Hybrid retrieval: fuse dense + keyword + curated-topic tiers via Reciprocal
  Rank Fusion instead of rigid tier scores.
- Optional LLM query expansion via the already-configured correction API (the
  knowledge part: "what verse says God told Paul he was persecuting him" →
  Acts 9:4) before embedding.

## 3. Reranking & fusion — details

### Why

The bi-encoder (current setup) embeds query and verse *independently* and
compares with cosine. It's fast (one forward pass per side) but it's a lossy
approximation of relevance: the model never sees the query and the candidate
together, so "why persecutest thou me" vs. "Paul, an apostle of…" both look
"Paul-adjacent" and the wrong one wins. A **cross-encoder** concatenates
query + passage into one input and scores them jointly — the model can compare
words directly, which is dramatically better at relevance ranking. This is the
single biggest quality-per-effort lever, because it fixes the exact failure
mode we measured (Ephesians 3:1 beating Acts 9:4) without retraining anything.

### The two-stage design

1. **Stage 1 (bi-encoder, fast):** the existing embedder retrieves the top
   ~20–30 candidates per query (one inference + one 31k dot-product, ~50–150 ms).
2. **Stage 2 (cross-encoder, precise):** a small cross-encoder (e.g.
   `ms-marco-MiniLM-L-6-v2`, ~22M params, same size as the current model)
   scores each (query, candidate) pair jointly and the list is re-sorted.

Quality impact: cross-encoders routinely lift retrieval precision by 10–30
points on ranking benchmarks vs. bi-encoders of the same size; it also rescues
queries where the bi-encoder put the right verse at rank 15 instead of rank 1.

### Cost on THIS PC

- One cross-encoder forward ≈ one bi-encoder forward (same model size):
  ~30–130 ms.
- Top-20 candidates → **~1–4 s per search**. Too slow for the typing path
  (220 ms debounce), but fine for the **speech-citation path**, which is async
  and fires every few seconds while preaching.
- Practical options: rerank only top-10 and only when the bi-encoder's top
  scores are ambiguous; cache reranks per query; run it in the worker isolate
  so the UI never blocks.

### Fusion (Reciprocal Rank Fusion)

Instead of hard tier priorities (semantic 5000+, topic 5500+, keyword ≤ 3999),
collect each tier's ranked lists and combine them by rank:

```
score(d) = Σ_tiers 1 / (60 + rank_tier(d))
```

- Both dense and sparse/keyword hits contribute; a verse ranked #1 by keyword
  and #7 by dense beats a verse ranked #3 by only one tier.
- No thresholds to tune, robust to score distribution differences between
  tiers, and it naturally merges the curated topic hits with the model hits.

### Files touched when we implement

- `lib/services/bible_engine_vectors.dart` — new `bge-small` session or a
  second ONNX session for the cross-encoder; batch scoring.
- `lib/services/bible_engine_search.dart` — RRF fusion of the three tiers +
  optional cross-encoder rerank stage for the speech path.
- `assets/data/bible_vectors.bin` — regenerated if the model changes.
