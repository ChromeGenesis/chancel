# Embedding model improvements

## Status: gte-small integrated, no prefix (Aug 2026)

- Model swapped to `thenlper/gte-small` int8 (33.8 MB) at
  `assets/data/model_quantized.onnx` — byte-identical `vocab.txt`, same 384-dim,
  same I/O (`input_ids/attention_mask/token_type_ids → last_hidden_state`),
  zero structural code changes. Old models + vectors: `.freebuff/backup/`.
- **No retrieval instruction** — gte-small was trained without one; the
  bge-style prefix hurt ranking (45-probe A/B: 28/45 vs 24/45). Queries and
  passages embed identically, matching the shipped `bible_vectors.bin`.
- Vectors regenerated: fp16 LE, 31102×384, L2-normalized; self-check vs the
  shipped model: Psalms 23:1 / John 3:16 both rank #1 (cos > 0.99).
- Every gold match in the benchmark scores ≥ 0.52, so the app's 0.48/0.52
  minimums never drop a correct semantic hit (bge dropped 15 of 75 at 0.52,
  MiniLM ~41) — the swap also fixed silent threshold losses.
- Revert: `.freebuff/backup/` (and git).

## Benchmark: gte vs bge vs MiniLM (75 probes, this PC)

Probes = 49 curated (stories, famous verses, natural phrasing) + 26 verse
paraphrases mined from the bundled NLT/MSG translations. Each model ranks
against its own vectors; ms = tokenize + 64-token inference, median of 40.
Harness: `.freebuff/bench_models.py`.

| model | hit@1 | hit@10 | MRR | medRank | ≥0.48 | ≥0.52 | ms/q |
|---|---|---|---|---|---|---|---|
| MiniLM (original) | 22/75 | 31/75 | 0.342 | 80 | 37/75 | 34/75 | ~36 |
| bge-small + prefix | 20/75 | 34/75 | 0.326 | 29 | 70/75 | 60/75 | ~87 |
| **gte-small (shipped)** | **25/75** | **36/75** | **0.390** | **23** | **75/75** | **75/75** | ~92 |

- gte wins every accuracy metric; on the 49 curated probes alone: hit@10
  36 vs 34 (bge) vs 31 (MiniLM). Speed is ~90 ms for gte and bge (within
  noise); MiniLM ~36 ms — the swap buys accuracy, not speed.
- **0/26 paraphrase probes for all three models**: a full paraphrased verse
  sentence (e.g. NLT John 3:16) does not map to its KJV verse semantically.
  Keyword/topic tiers rescue these in-app; closing this gap is the
  fine-tune's job (plan #2).
- Remaining curated misses are knowledge queries (the topic tier covers them
  in-app): "david killed goliath" (180), "why are you persecuting me" (166),
  "judas betrayed jesus" (190), "noah built the ark" (106), "feeding the five
  thousand" (62), "love is patient" (303 — KJV says "charity").

## Rerank + fusion benchmark (18 probes, simulated against the real app tiers)

| config | hit@1 | hit@10 | MRR | avg ms |
|---|---|---|---|---|
| semantic only (gte) | 2/18 | 9/18 | 0.19 | 31 |
| **app as-is** (topics + semantic + keyword) | **16/18** | **18/18** | **0.93** | ~1 |
| RRF fusion of the three tiers | 15/18 | 18/18 | 0.88 | ~1 |
| RRF + ms-marco cross-encoder rerank | 9/18 | 16/18 | 0.59 | ~800 |

Verdicts:
- **App as-is is near-optimal** (18/18, MRR 0.93). The model swap raised the
  semantic floor; curated topics carry the stories.
- **RRF fusion ≈ current ordering** — no clear win, keep current tier order.
- **Off-the-shelf cross-encoder rerank: NO** — slower (~800 ms) AND worse
  (web-trained, demotes correct story matches). Skip unless fine-tuned on
  Bible pairs.
- Two gaps found and fixed via new topics: "faith and love" (KJV says
  "charity") and "feeding the five thousand" ("five" vs "5000") → 18/18.

## Hardware reality (measured on this PC)

Intel Core i5-3210M (2012, 2c/4t, no AVX2), 12 GB RAM — CPU-only inference,
no torch → **can't fine-tune on this PC**. Re-embedding 31k verses ≈ 19–35
min one-time.

## The diagnosis

The failing queries ("paul persecuting christians") are **knowledge queries**,
not similarity: the model scores Acts 9:4 at 0.24 while "Paul, an apostle
of…" letter openings rank 0.6–0.65. No stock model knows Saul = Paul. Fix is
layered: better model + knowledge tier + (optionally) fine-tune.

## Plan (ranked)

1. **gte-small swap — DONE.** Drop-in (same vocab/architecture), better
   retrieval, same cost. (bge-small + prefix was the intermediate step.)
2. **Fine-tune on the 8 bundled translations — the real lever.** The
   benchmark's 0/26 paraphrase-verse result is exactly what this targets:
   31,102 aligned verses × 8 translations ≈ 205k paraphrase pairs → model
   learns "why persecutest thou me" ≈ "why are you persecuting me?". Run on
   Colab (free T4, minutes); can't run here (no AVX2). Complete notebook:
   **`docs/finetune-colab-notebook.md`** (pairs, MNRL fine-tune, eval, int8
   ONNX export, bin regen) — trains gte-small **without** the prefix. Add
   hand-written query-style pairs for the story queries ("david killed
   goliath" → 1 Samuel 17) — the first (bge) run improved psalm/faith/
   walk-on-water queries but not those.
3. **Reranking & fusion — measured, skip.** Fusion (RRF) ≈ current; stock
   cross-encoder actively hurts. Revisit only with a Bible-fine-tuned
   cross-encoder.
4. **Cheap pipeline wins (later):** LLM query expansion via the existing
   correction API; typo-tolerant keyword search.
