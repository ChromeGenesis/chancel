# Rhema — Feature Backlog & Known Issues

Status legend: `[x] done · [~] in progress · [ ] backlog`

## Live display & preaching

- [x] **Rehearsal mode** — preview verses/songs/media/theme locally without touching the projector; GO LIVE applies. (F6 / header button)
- [x] **Per-slide transitions** — fade/cut/slide/zoom/blur timing with customizable speed per theme.
- [x] **Live service countdowns & sermon timers** — pre-service presets, synchronized live broadcasting, glowing/ring/sanctuary styles, overtime counting.
- [x] **Live lower-third alerts & scrolling tickers** — smooth right-to-left marquee across the bottom of the screen for nursery calls, parking notices, announcements, and urgent pastor alerts without disrupting live scripture/lyrics/media.
- [x] **Custom background uploads & media deck** — photo/video playback with live transport controls and full-bleed projection.
- [ ] **Passage ranges** — push "John 3:16–21" as a multi-verse slide with paging instead of single verses.
- [ ] **Follow-along mode** — speech pipeline auto-advances the projector as the pastor reads through a passage (chained verses, manual override).
- [ ] **Dual-translation display** — displayed translation + pastor's preferred translation as a sub-line.
- [ ] **Bible reading teleprompter** — operator-side "next verses ahead" preview so you always know what's coming.
- [ ] **Slide groups / scenes** — batch theme + content into one-key scenes (Worship / Sermon / Prayer).
- [ ] **Projector aspect-ratio presets** — save per-monitor bounds/fullscreen (16:9, 4:3, 1366×768) and restore on launch.

## Speech pipeline

- [ ] **Auto-push confidence gating** — only auto-push strong detections; low-confidence ones surface a one-key confirm card.
- [ ] **Deepgram drop recovery** — buffer the mic stream, auto-reconnect with backoff, replay the gap so transcription never loses a section.
- [ ] **Learning corrections** — operator edits to misheard lines feed the offline misrecognition dictionary over time.
- [ ] **Verse staging queue** — explicit staged-verses runway from the Spoken References strip, one click to push.

## Planning & prep

- [ ] **Order of service** — build Sunday's flow (songs → verses → media) beforehand and arrow through it live.
- [ ] **Sermon outline mode** — paste the outline; app pre-resolves each bullet to a verse and generates the slide sequence.
- [ ] **Sermon notes / prep panel** — collect verses during the week into a service file.
- [ ] **Auto service log / recap** — timestamped history of what was shown; auto-generated recap for the pastor.

## Robustness & reach

- [ ] **Phone/web remote** — WebSocket control server so the operator can advance from anywhere in the room.
- [ ] **Operational health strip** — status chips for Deepgram connection, correction LLM latency, projector sync freshness.
- [ ] **Rehearsal cross-check** — reminder when the projector has been idle while the operator is not in rehearsal.

## Known issues

- [x] **Search stutter while typing references** ("psa 12:3", noticeable at the `:`) — semantic search was falling back to on-UI-thread inference while the worker initialized; fixed by pre-warming the index + vector worker at startup and never running sync inference on the UI thread (skip semantic until the worker is up).
- [x] **Phantom verse results** ("psa 23:19" → Psalm 23 has only 6 verses) — reference parser now bounds-checks chapters/ranges, direct lookup verifies the verse text before returning a card, and getVerseText skips the network fallback for chapters absent offline.
