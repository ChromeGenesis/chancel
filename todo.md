# Rhema — Performance Audit TODO

> Generated 2026-09-05 from a 6-agent + main-agent sweep audit (152 Dart files, ~39.5k lines).
> ~100 deduplicated findings, ranked by impact: **P0 Critical → P1 High → P2 Medium → P3 Low**.
> Rank # is global (highest impact first). Check items off as they're fixed.

---

## Systemic drains (the 4 big themes)

1. **App-wide rebuilds** — video progress ticks at 4 Hz and mic audio at 10–30 Hz each rebuild the *entire* operator window, including hidden `IndexedStack` tabs.
2. **Full-resolution image decoding** — **zero** `cacheWidth` in the whole codebase; 8 `Image.file` sites decode camera-original photos (48–96 MB decoded each).
3. **Full-state JSON IPC** — every display mutation and a 1-second poll re-serialize the entire `DisplayState` (which grows forever — stale payloads ride along) between operator and TV windows.
4. **Regex/parse churn** — ~66 inline `RegExp` constructions in hot paths (per keystroke / per build / per frame).

---

## Top 10 — best bang-for-buck execution order

- [x] 1. **#10** — hoist 2 regexes in `song_models.dart` (1-line fix, hottest path in the app)
- [x] 2. **#1 + #2 + #3** — kill root-level rebuilds (display updates + mic meter + video progress)
- [x] 3. **#5, #6, #7, #33** — add `cacheWidth` to all 8 `Image.file` sites + downscale thumbnails (~300 MB RAM total)
- [x] 4. **#8** — `RepaintBoundary` on the alert ticker (1 line, protects the projector)
- [x] 5. **#13 + #14** — debounce/upsert the service-plan persistence
- [x] 6. **#4** — stamp-check the Strong's DB instead of loading 82.7 MB
- [x] 7. **#18** — generation-only display poll
- [x] 8. **#30 + #34** — bundle fonts, delete the unused 47 MB zip
- [x] 9. **#12** — never build the 31k-verse index on the UI thread
- [x] 10. **#28** — stop sync-decoding 500 songs' lyrics at startup

---

## Tier 1 — P0 Critical (13)

- [x] **#1 `lib/screens/operator_screen.dart:135` — Root setState on every DisplaySync notification.** Root `setState` on every DisplaySyncService notification (incl. 4 Hz video progress) rebuilds all 5 workspaces inside the `IndexedStack`, including hidden tabs. **Fix:** diff state generation / scoped listeners on dependent subtrees only. **Gain:** eliminates 4 Hz app-wide rebuilds during video.
- [x] **#2 `lib/screens/operator_screen.dart:431` — Mic level rebuilds whole app per audio chunk.** Mic `onVolume` calls `setState` per PCM chunk (10–30 Hz) → whole console rebuilds to move a 7-bar meter; same path for `onInterim`. **Fix:** `ValueNotifier<double>` + `ValueListenableBuilder` in `_MicControl`/speech strip. **Gain:** 10–30 rebuilds/s → 0 app-wide.
- [x] **#3 `lib/services/display_sync.dart:627-642` — 4 Hz video-progress notifyListeners.** `updateVideoProgress` allocates full `DisplayState.copyWith`, bumps generation, notifies 4×/s (feeds #1); also spams every sub-window listener. **Fix:** split video position into its own lightweight `ValueNotifier<int>` for transport widgets only. **Gain:** whole-app rebuilds → 2 widgets.
- [x] **#4 `lib/services/bible_engine_interlinear.dart:36` — 82.7 MB asset load just for a size check.** First Strong's use does `rootBundle.load` of the 82.7 MB Strong's DB to compare file sizes even when the local DB is fine. **Fix:** stamp file / baked size constant (same pattern as the other 2 DBs). **Gain:** ~83 MB RAM spike + multi-hundred-ms first-use stall gone.
- [x] **#5 `lib/screens/operator/media/media_photos_grid.dart:207-226` — Full-res photo decode ×2 + blur per grid card.** Every photo card decodes the camera original (~48 MB decoded) twice — once for a sigma-16 `ImageFiltered` blurred backdrop — no `cacheWidth`; grid lives in hidden `IndexedStack` tab. **Fix:** `cacheWidth: ~800` on both images; replace per-card blur with a color fill. **Gain:** ~100 MB less RAM; scroll jank gone.
- [x] **#6 `lib/widgets/video_thumbnail_worker.dart:63` + `lib/screens/operator/media/video_card_item.dart:90-108` — Thumbnails at native video resolution.** `_player.screenshot()` captures at full decode size (1080p ≈ 8 MB, 4K ≈ 33 MB decoded each), rendered twice per card, no `cacheWidth` → 100–400 MB for a visible grid. **Fix:** downscale capture to ~640 px before writing; `cacheWidth: 480` on both images. **Gain:** 100–400 MB → ~10 MB; decode jank gone.
- [x] **#7 `lib/screens/tv_display_screen.dart:531` — Projector decodes full-res photos.** 12–24 MP photos decode to 48–96 MB (>100 MB peak during cross-fade); each switch hitches the projector. **Fix:** `cacheWidth: 1920` + `gaplessPlayback: true`. **Gain:** no hitch on photo switches.
- [x] **#8 `lib/screens/tv/tv_alert_ticker.dart:192` — 60 fps full-screen repaints during alerts.** Marquee has no `RepaintBoundary` → every animation frame repaints the entire 4K TV screen (background, content, watermark) for the whole alert. **Fix:** wrap ticker/`ClipRect` in `RepaintBoundary`. **Gain:** 60 fps full-screen repaints → lower-third band only.
- [ ] **#9 `lib/widgets/new_song_modal.dart:208` — Lyrics re-parsed 3× per keystroke.** `_parsedSections` + `_bilingualLineCount` ×2 all re-run `parseLyricsToSections` per keystroke + whole 980 px modal rebuilds; pasted 100-line hymn ≈ 300 line-parses/keystroke. **Fix:** parse once per change, cache in state, debounce preview ~150 ms. **Gain:** editor typing/paste stall eliminated.
- [x] **#10 `lib/models/song_models.dart:53,63` — Two RegExps constructed per `ParsedLyricLine.parse`.** Runs per lyric line in search tiles, preview grid, editor — hundreds of regex allocations per frame. **Fix:** hoist to `static final`. **Gain:** biggest micro-win in the codebase (1-line fix).
- [ ] **#11 `lib/services/song_search_ranker.dart:262-266` — scoreSong hot loop regexes every line of every candidate per keystroke.** Builds 2 regexes inline + `normalizeDiacritics` for every line of ~100 full-lyric songs + all custom songs per keystroke. **Fix:** hoist regexes; cache per-song normalized title/artist/word-sets. **Gain:** per-keystroke allocations drop ~10×.
- [x] **#12 `lib/services/bible_engine_dataset.dart:191` — 31k-verse index build can run synchronously on UI isolate.** If prewarm isolate hasn't finished (or failed), `_ensureIndexed` runs 5 regex passes + ~620k posting inserts on the caller thread → 0.5–2 s freeze. **Fix:** fallback path awaits the same in-isolate build. **Gain:** worst-case freeze eliminated.
- [x] **#13 `lib/screens/operator/order_of_service/service_inspector_pane.dart:352` — Full SQLite plan rewrite per keystroke.** Notes field → `savePlan` does `DELETE FROM service_cues` + re-INSERT of all cues, synchronously, then notifies all listeners — and re-fires the cue to the projector if live. **Fix:** debounce ~500 ms / save on blur; upsert single cue; only `fireCue` on content change. **Gain:** per-keystroke SQLite rewrite + projector spam gone.

## Tier 2 — P1 High (21)

- [x] **#14 `lib/services/service_order_service.dart:175` — Every cue mutation rewrites whole plan table.** DELETE-all + re-INSERT-all with `json.encode` per payload, sync on UI thread, on every add/edit/toggle/reorder. **Fix:** `INSERT OR REPLACE` per changed cue. **Gain:** cost no longer grows with plan size.
- [ ] **#15 `lib/screens/operator/sidebar_schedule_tray.dart:635-656` — Sync disk I/O + full-res decode per tile per build.** `File.existsSync()` per tile per build + full-res photo decoded into a 28 px thumb (no `cacheWidth`). **Fix:** cache existence at cue-add; `cacheWidth: 56`. **Gain:** disk I/O + tens of MB per tile gone.
- [ ] **#16 `lib/screens/operator/sidebar_schedule_tray.dart:276` — Tray rebuilds on every sync notification.** 4 Hz rebuilds re-running `isCueLive` string ops per tile even when nothing relevant changed. **Fix:** compare live-state before `setState`; scoped `ListenableBuilder`. **Gain:** idle rebuilds → 0.
- [ ] **#17 `lib/screens/operator/order_of_service_view.dart:44` — Whole run-sheet rebuilds per sync notification.** Even while hidden in `IndexedStack`; per-card `isCueLive` at video-progress frequency. **Fix:** gate on live/selected signature change. **Gain:** same.
- [x] **#18 `lib/main.dart:88-91` + `lib/screens/tv_display_screen.dart:63,177` — 1 s poll re-encodes full DisplayState forever.** Both windows pay full JSON encode+decode+parse every second even when idle; TV decodes before checking generation. **Fix:** add `get_display_generation` IPC; fetch full state only on change. **Gain:** idle JSON churn → ~nothing.
- [x] **#19 `lib/services/display_sync.dart:96-98` + `lib/models/display_models.dart:331` — Full cumulative state broadcast per commit.** `copyWith` lacks clear flags so stale scripture/song/media payloads (interlinear ≈ 15–90 KB) ride along on every commit forever. **Fix:** add clear flags; ship only the active content type's payload. **Gain:** smaller payloads on every commit.
- [x] **#20 `lib/screens/operator/monitor/monitor_video_deck.dart:71-77` — Scrubber drag spams full-state IPC.** `Slider.onChanged` → `seekVideo` → full JSON broadcast per pointer tick. **Fix:** local slider during drag; throttled seek on drag end. **Gain:** dozens of broadcasts/s → 1.
- [ ] **#21 `lib/services/bible_engine_search.dart:358` — Up to 3 ONNX inferences + 11.9M-MAC scans per utterance.** Semantic tier runs sequential full-corpus scans per candidate phrase (~100–450 ms serialized). **Fix:** one vector query per utterance unit; cache phrase embeddings. **Gain:** speech citation latency cut ~⅔.
- [ ] **#22 `lib/services/bible_engine_search.dart:757` — No single-flight on typing-path vector fallback.** Fast typing queues stale full-corpus inference jobs (serial worker). **Fix:** seq-guard in-flight request, drop superseded. **Gain:** no queued stale inference.
- [ ] **#23 `lib/services/bible_engine_search.dart:545` — ~25 regex passes per verse in `_rankVerses`.** `normalizeSpokenWords` per verse × up to 100 verses per search (10–40 ms on UI isolate in fallback path); trailing `.toLowerCase()` redundant. **Fix:** rank on `verse.text.toLowerCase()`. **Gain:** thousands of regex scans per search gone.
- [ ] **#24 `lib/services/song_engine_isolate.dart:299` — Full lyric payloads round-tripped across SendPort per keystroke.** `toJson` → structured copy → `fromJson` + extra `Map.from` for ~100 songs per keystroke (~2 copies of all lyrics). **Fix:** send raw `sections_json` string; decode lazily; cap window. **Gain:** per-keystroke copy volume ~½.
- [ ] **#25 `lib/services/song_engine_isolate.dart:297` — Dart re-ranks what SQL already ordered.** `rankSongs` re-scores all ~100 FTS candidates + `prepareQuery` runs twice per search. **Fix:** pass `qPrep` through; cap Dart re-rank to ~30. **Gain:** duplicate ranking gone.
- [ ] **#26 `lib/screens/operator/songs_view.dart:269` — Whole SongsView rebuilds per sync notification.** Search field, chips, list, and pane all rebuild at 4 Hz during video. **Fix:** narrow listener to `activeSongSlide`. **Gain:** idle rebuilds → 0.
- [ ] **#27 `lib/widgets/shared/song_list_tile.dart:95` — `findBestLyricMatch` per visible tile per rebuild.** Walks all sections/lines (regex per line) on the UI thread after every keystroke's results land (~15 tiles × ~30 lines in one frame). **Fix:** precompute matches per search batch, pass into tile. **Gain:** ~450 line-parses per frame → 0.
- [x] **#28 `lib/services/song_engine.dart:154` — Startup sync-decodes 500 full songs on UI isolate.** `sections_json` (complete lyrics) JSON-decoded for 500 rows during init. **Fix:** decode lazily / hydrate in worker isolate. **Gain:** startup stall removed.
- [x] **#29 `lib/services/theme_service.dart:392,425` — ThemeData constructed on every getter access.** `darkTheme`/`lightTheme` getters build 4 fresh `ThemeData` per notification rebuild. **Fix:** cache, invalidate on accent/theme change. **Gain:** multi-ms per theme rebuild.
- [x] **#30 `pubspec.yaml` — google_fonts fetched over HTTP at runtime.** Outfit/Merriweather/etc. load over the network on first use — offline church gets fallback fonts + relayout after fetch (or never). **Fix:** bundle .ttf files in pubspec `fonts:`; `GoogleFonts.config.allowRuntimeFetching = false`. **Gain:** deterministic startup, brand fonts offline.
- [ ] **#31 `lib/services/video_duration_cache.dart:28-33` — Startup spawns N concurrent mpv players.** Duration probing fires one full mpv `Player` per video simultaneously at startup; persists prefs after every probe. **Fix:** probe sequentially / cap at 2; debounce persist. **Gain:** startup CPU/RAM spike gone.
- [ ] **#32 `lib/screens/operator/media/media_videos_grid.dart:55-61,139` — Grid rebuilds 4 Hz + sync disk stats in build.** `existsSync`/`lengthSync` in `itemBuilder` per card per tick. **Fix:** filter listener to `activeVideoPath`; cache existence in manager. **Gain:** N×4 Hz disk stats → 0.
- [x] **#33 `lib/screens/operator/monitor/monitor_screen_preview.dart:404` — Live monitor decodes full-res original for a 330×200 pane.** Also again in the fullscreen dialog. **Fix:** `cacheWidth: 700`. **Gain:** ~90 MB per photo gone.
- [x] **#34 `assets/data/sqlite_backups.zip` (47 MB) — Unused asset in every install.** `AppAssets.sqliteBackupsZip` referenced nowhere in lib/ or windows/. **Fix:** delete asset + dead constant. **Gain:** −47 MB install & build payload.

## Tier 3 — P2 Medium (37)

- [ ] **#35 `lib/models/bible_models.dart:91` — `IndexedVerse.words` retains dead tokenized sets.** Never read after index build; ~40–60 MB per indexed translation stays resident. **Fix:** tokenize into a local during build; drop field. **Gain:** 40–60 MB freed.
- [ ] **#36 `lib/services/bible_engine_search.dart:420` — `_postingsFor` re-fetched repeatedly.** Sort comparator calls it twice per comparison; intersection re-calls per keyword — fresh Sets/Lists each time. **Fix:** fetch once into a map, reuse. **Gain:** big win on common words.
- [ ] **#37 `lib/services/aho_corasick_spotter.dart:486,175` — Fuzzy pass re-lowercases every alias per token.** ~260 capped Levenshtein DPs per token + inline `RegExp(r'\d')` per token. **Fix:** precompute lowercase alias map + static regex. **Gain:** thousands of allocs/utterance gone.
- [ ] **#38 `lib/services/bible_engine_search.dart:236,256,521,533` — RegExp literals compiled in hot paths.** Unicode punct class + phrase regexes per utterance/search. **Fix:** hoist to top-level `static final` (pattern already used at `bible_engine.dart:104`). **Gain:** alloc churn ↓.
- [ ] **#39 `lib/services/bible_speech_parser.dart:481` — Full alias-regex sweep 6–10× per utterance.** `detectBibleReferencesFromWindow` re-runs `detectBibleReferences` per segment/pair/joined window; each re-runs ~20 regex normalizations + ~280 aliases × 3 regexes. **Fix:** detect once on joined window / let AC spotter nominate books. **Gain:** several thousand regex scans/utterance.
- [ ] **#40 `lib/services/bible_engine_vectors.dart:98` — 23.9 MB vector buffer deep-copied across SendPort.** Typed data copied on send, doubling transiently to ~48 MB. **Fix:** `TransferableTypedData.fromList`. **Gain:** ~24 MB transient copy gone.
- [ ] **#41 `lib/services/bible_engine_vectors.dart:216` — ONNX output materialized as boxed nested lists.** ~25k boxed doubles behind dynamic lists per inference. **Fix:** read flat `Float32List`, mean-pool from it. **Gain:** less GC per inference.
- [ ] **#42 `lib/services/speech_citation_controller.dart:152,370` — No single-flight on `detectCitations`.** Fired unawaited per utterance while `flushCorrection` can start overlapping runs that race on `_detectedVerses`. **Fix:** `_detecting` flag + dirty-bit re-run. **Gain:** no duplicate heavy pipelines.
- [ ] **#43 `lib/services/bible_engine_search.dart:737,767` — N+1 sequential verse fetches.** Topic/vector tiers `await getVerseText` one-by-one (up to 10–20 serial DB round-trips per search). **Fix:** `Future.wait` after parsing refs. **Gain:** one batched fetch.
- [ ] **#44 `lib/screens/tv/tv_countdown_render.dart:50,120` — Countdown rebuilds 5×/s + keeps ticking after finish.** 200 ms timer + bare `setState` re-lays-out digits and re-renders `blurRadius: 36` glow. **Fix:** 1 s tick, early-out on unchanged string, stop when finished. **Gain:** 80% countdown rebuilds gone.
- [ ] **#45 `lib/widgets/alert_editor_modal.dart:166,180` — Every keystroke recreates ticker State.** Preview key embeds text → AnimationController dispose/recreate, marquee restarts per character. **Fix:** drop text from key; scope rebuild to preview. **Gain:** smooth editor preview.
- [ ] **#46 `lib/widgets/splash_editor_modal.dart:201,219,234` — Per keystroke, 13 splash preview trees rebuild.** Each template thumbnail is a full `ChurchSplashView` with ~6 Texts. **Fix:** `ValueListenableBuilder` per field. **Gain:** typing jank gone.
- [ ] **#47 `lib/screens/tv/tv_alert_ticker.dart:79` — Measurement TextPainters accumulate.** One native laid-out paragraph retained per measurement until dispose (1 per keystroke via #45). **Fix:** dispose previous in `_setupMarquee`. **Gain:** no native paragraph leak.
- [ ] **#48 `lib/screens/operator/media/media_countdowns_deck.dart:94-96` — 250 ms timer setStates whole deck.** Runs while tab hidden in `IndexedStack`; 6 Draggable cards + transport strip rebuild 4×/s. **Fix:** standalone ticking widget + `TickerMode`/visibility. **Gain:** 4 Hz rebuilds → digit widget only.
- [ ] **#49 `lib/widgets/video_thumbnail_worker.dart:29,99` — Creates the VideoController it documents avoiding.** `Offstage` still builds → native texture allocated for a screenshot-only worker. **Fix:** drop controller/widget; screenshot headless. **Gain:** native GPU resources freed.
- [ ] **#50 `lib/screens/operator/monitor/live_monitor_video_preview.dart:101` — `existsSync()` in `didUpdateWidget` at 4 Hz.** Blocking filesystem stat before early-out on every rebuild during playback. **Fix:** cache per `_loadedPath`. **Gain:** blocking stat per tick gone.
- [ ] **#51 `lib/services/video_thumbnail_manager.dart:36-45,119` — Sync disk scans of whole thumbnail cache.** `existsSync`+`lengthSync` per video at startup and per queue item, on the UI isolate. **Fix:** async forms. **Gain:** UI thread unblocked.
- [ ] **#52 `lib/services/media_engine.dart:21-30` + `lib/services/service_order_service.dart:24-30` — Startup loads run twice.** Constructor starts `_load*()` unawaited, then `init()` re-runs the same load (`_isLoaded` still false). **Fix:** memoize in-flight future in constructor. **Gain:** startup DB work halved.
- [ ] **#53 `lib/services/database/app_database.dart:179-183` — `getAllPlans()` N+1.** One SELECT per plan for cues; called twice at startup (again after seeding). **Fix:** one joined/grouped query. **Gain:** fewer round-trips.
- [ ] **#54 `lib/services/database/app_database.dart:290-330` + 4 cue pickers — `getPresets()` sync query from `build()`.** Run directly in widget build (twice per rebuild in stage picker). **Fix:** cache presets in service; load in `initState`. **Gain:** sync SQL per rebuild → 0.
- [ ] **#55 `lib/screens/operator/scriptures_view.dart:269,559` — Double rebuild per verse change.** Full-view listener + inner ListenableBuilder whose scope covers the whole verse list & stepper. **Fix:** drop full-view listener; scope builder to reference change. **Gain:** 2 passes → 1 scoped.
- [ ] **#56 `lib/screens/operator/operator_screen.dart:85` — Interlinear chapter loads strictly sequentially.** 176 awaited verse queries for Psalm 119. **Fix:** `Future.wait` batches of ~16. **Gain:** chapter render latency ~×16.
- [ ] **#57 `lib/screens/operator/operator_screen.dart:76` — `_interlinearCache` grows unbounded.** Every visited chapter accumulates word lists, no eviction. **Fix:** LRU cap / reuse engine cache. **Gain:** bounded memory.
- [ ] **#58 `lib/services/song_engine.dart:97-112` — `resolveSong` lowercases all 4,346 titles twice per call.** Plus inline regexes; called per cue resolution. **Fix:** maintain lowercased-title index map. **Gain:** O(n) string ops → O(1).
- [ ] **#59 `lib/services/song_engine.dart:298` — Sync fallback search on UI isolate when worker not ready.** First ~second after launch, keystrokes run FTS + trigram + 100-row decode on the UI thread. **Fix:** queue until worker ready. **Gain:** no first-second jank.
- [ ] **#60 `lib/services/song_engine.dart:456` — Song save double-persists.** Sync INSERT to worship DB + second write to app DB + full custom-lib reserialize to worker. **Fix:** single SSOT write; delta to worker. **Gain:** halved write path.
- [ ] **#61 `lib/services/song_engine_isolate.dart:38` — `lower(sections_json) LIKE` lowercases megabytes per keystroke.** Lyrics-phrase boost runs on full lyric JSON of every FTS-matched row before LIMIT. **Fix:** precomputed lowercase `lyrics_text` column. **Gain:** SQL-side per-keystroke cost ↓.
- [ ] **#62 `lib/services/song_engine_isolate.dart:126` — `syncCustomSongs` reserializes whole custom library per mutation.** Even though only one song changed. **Fix:** `upsert_custom_song` / `delete_custom_song` deltas. **Gain:** O(library) → O(1).
- [ ] **#63 `lib/widgets/shared/highlighted_text.dart:76` — Span cache invalidated per keystroke.** Key includes query → all visible tiles rebuild spans; each miss builds 2 regexes + normalizes diacritics. **Fix:** static finals; reuse `prepareQuery` tokens. **Gain:** per-keystroke span rebuilds ↓.
- [ ] **#64 `lib/services/display_service.dart:14-18` — `otherWindows()` = 2 platform-channel round trips per broadcast.** Fresh `WindowController.fromCurrentEngine()` + `getAll()` per commit. **Fix:** cache controller list; invalidate on window create/close. **Gain:** IPC latency per commit ↓.
- [ ] **#65 `lib/screens/operator/media/media_splash_deck.dart:45-47` — Splash deck rebuilds all previews per sync tick.** Including 4 Hz video ticks; stays alive in hidden `IndexedStack`. **Fix:** compare `churchSplash.id`/`isSplashLive` first. **Gain:** idle rebuilds → 0.
- [ ] **#66 `lib/screens/tv_display_screen.dart:186,348` — Double setState per poll/broadcast.** Explicit `setState` + listener-triggered one. **Fix:** remove duplicate. **Gain:** half the TV rebuilds.
- [ ] **#67 `lib/services/display_theme_renderer.dart:314` + `lib/widgets/shared/text_style_cache.dart:61` — Style cache defeated + unbounded.** `copyWith(shadows:)` per Text per build; FontStyleCache map grows forever. **Fix:** bake shadows into cache key; cap map. **Gain:** cached styles actually cached.
- [ ] **#68 `lib/services/database/app_database.dart:59-61` — 13 `CREATE ... IF NOT EXISTS` statements parsed every warm launch.** **Fix:** gate DDL on `PRAGMA user_version`. **Gain:** startup DDL gone.
- [ ] **#69 `lib/services/database/app_database.dart:38-39` — `synchronous` never set.** WAL runs at FULL fsync for every plan/cue/media write. **Fix:** `PRAGMA synchronous=NORMAL`. **Gain:** every write faster.
- [ ] **#70 `lib/services/settings_service.dart:62-63` + `lib/services/secure_settings.dart:19-24` — Serial awaits on pre-first-frame path.** Prefs + 2 DPAPI secure-storage reads sequential before `runApp`. **Fix:** `Future.wait` / defer secrets. **Gain:** startup ms.
- [ ] **#71 `lib/services/theme_service.dart:246-277` — `_loadTheme` runs twice; notifies twice.** 4 extra MaterialApp rebuilds pre-first-frame. **Fix:** memoize; notify once. **Gain:** redundant rebuilds gone.

## Tier 4 — P3 Low (29)

- [ ] **#72 `lib/screens/operator/scriptures/scripture_sheets.dart:66` — `ListView(children:)` materializes 80 RichText rows at once.** **Fix:** `ListView.builder`. **Gain:** sheet open cost.
- [ ] **#73 `lib/screens/operator/scriptures_view.dart:608` — GlobalKey allocated per verse card.** Only needed for scroll-to-target. **Fix:** key only the pending target. **Gain:** element bookkeeping ↓.
- [ ] **#74 `lib/screens/operator/operator_screen.dart:586` — `runtimeType.toString().contains(...)` per keydown.** 4+ transient strings per key. **Fix:** `primaryFocus` EditableText check. **Gain:** per-keypress allocs.
- [ ] **#75 `lib/services/service_order_service.dart:35` + `schedule_tray_service.dart:28` + `splash_templates.dart:85` — `List.unmodifiable` defensive copy on every getter read in builds.** **Fix:** cache one view per mutation. **Gain:** alloc churn in rebuilds.
- [ ] **#76 `lib/services/schedule_tray_service.dart:61-69` — Full JSON re-encode + prefs rewrite per mutation, no debounce.** (DisplaySync already debounces 800 ms.) **Fix:** debounce ~500 ms + flush on close. **Gain:** write amplification ↓.
- [ ] **#77 `lib/services/settings_service.dart:181-190` — 7 parallel prefs writes.** Each triggers a full prefs-file rewrite on Windows. **Fix:** sequential / single pass. **Gain:** I/O on save ↓.
- [ ] **#78 `lib/services/database/app_database.dart:231-269` — Statements prepared+closed per call.** `savePlan` runs per cue edit. **Fix:** cache prepared statements. **Gain:** per-write overhead ↓.
- [ ] **#79 `lib/services/splash_templates.dart:170-175` — Obsolete-template DELETEs without transaction.** **Fix:** wrap in `BEGIN/COMMIT`. **Gain:** startup write cost ↓.
- [ ] **#80 `lib/screens/operator/songs_view.dart:350` — `_customSongs.any(...)` linear scan per visible tile per rebuild.** **Fix:** prefix/Set check. **Gain:** O(custom) → O(1).
- [ ] **#81 `lib/services/song_engine.dart:302,307` — Empty-query path copies the full 4,346-song list per call.** ~35 KB per keystroke-clear. **Fix:** return unmodifiable view. **Gain:** alloc per clear.
- [ ] **#82 `lib/widgets/songs/song_metadata_form.dart:88` — GlassSelect item list rebuilt per build.** **Fix:** `static final`. **Gain:** trivial alloc.
- [ ] **#83 `lib/services/song_search_ranker.dart:376` — Sort comparator: 4 usage-map lookups per comparison.** ~2,700 probes per keystroke. **Fix:** pre-resolve usage into scored records. **Gain:** sort cost ↓.
- [ ] **#84 `lib/services/bible_engine_vectors.dart:52` — 512 KB refs JSON + 30k vocab map parsed on UI isolate at mic start.** **Fix:** move to worker init. **Gain:** 10–30 ms off mic start.
- [ ] **#85 `lib/services/bible_engine_isolate.dart:118` — Worker JSON-encodes 100 verse rows when 50 requested.** Map-based payload. **Fix:** fetch limit; positional arrays. **Gain:** ~½ copy per search.
- [ ] **#86 `lib/services/bible_engine_interlinear.dart:151` — `_strongsCache` unbounded.** Full `kjv_def` text retained forever. **Fix:** evict at ~250 entries. **Gain:** bounded memory.
- [ ] **#87 `lib/services/transcript_corrector.dart:190` — Fresh RegExp per archaic word per line.** ≤84 compiles per 6-line batch on UI isolate. **Fix:** precompile static list. **Gain:** UI isolate allocs ↓.
- [ ] **#88 `lib/services/bible_speech_parser.dart:203` — Same transcript corrected/normalized 3–5× per utterance.** Across AC scan, `detectCitations`, `normalizeSpokenWords`, `correctLines`. **Fix:** normalize once on entry, pass through. **Gain:** redundant regex passes ↓.
- [ ] **#89 `lib/services/deepgram_live_service.dart:233` — VU callback 30–60 Hz into UI for a coarse meter.** **Fix:** throttle to ~10 Hz. **Gain:** callback stream ↓.
- [ ] **#90 `lib/services/deepgram_live_service.dart:126` — WebSocket subscription never cancelled in `stop()`.** Frames decoded until FIN. **Fix:** store + `sub.cancel()`. **Gain:** clean teardown.
- [ ] **#91 `lib/screens/tv/tv_scripture_render.dart:103` — `alignInterlinear` re-splits/re-aligns per build.** **Fix:** memoize by text identity. **Gain:** per-rebuild parse ↓.
- [ ] **#92 `lib/screens/tv/tv_song_render.dart:64` + `lib/services/display_theme_renderer.dart:241-249` — Lyric lines parsed twice per build.** `getSongScale` + render both call `ParsedLyricLine.parse`. **Fix:** parse once per slide payload, share. **Gain:** per-rebuild parse ↓.
- [ ] **#93 `lib/widgets/shared/glass_modal_shell.dart:147-150` — Identical rounded-rect clip applied twice per modal open.** **Fix:** keep one. **Gain:** clip ops ↓.
- [ ] **#94 `lib/widgets/glass_snackbar.dart:105,325` — Infinite pulse re-creates Icon/TextStyle per frame.** Glyph re-rasterization for 2.5 s. **Fix:** `Transform.scale` + static shadow. **Gain:** animation cost ↓.
- [ ] **#95 `lib/widgets/first_bank_giving_template.dart:256` — `SelectableText` on the projector.** Drags EditableText machinery into TV render for static text. **Fix:** plain `Text`. **Gain:** TV render cost ↓.
- [ ] **#96 `lib/widgets/shared/highlighted_text.dart:60,192-201` — Span LRU keyed by `style.hashCode`, 2000 entries.** Several MB + hash-collision risk. **Fix:** ~256 entries, identity key. **Gain:** memory + correctness.
- [ ] **#97 `lib/models/display_models.dart:386-387` — `churchSplash` serialized twice per payload.** Duplicate `churchLogo` key on every commit + poll. **Fix:** emit once, read-compat in `fromJson`. **Gain:** bytes per commit ↓.
- [ ] **#98 `lib/services/display_sync.dart:560-566` — Video commands await each window sequentially with 1.5 s timeout.** Broadcast path is concurrent. **Fix:** concurrent pattern. **Gain:** command latency ↓.
- [ ] **#99 `lib/widgets/shared/interlinear_text.dart:27` + `lib/screens/operator/order_of_service/cue_preview_pane.dart:259` + `lib/services/bible_engine_topics.dart:41` — Inline RegExp/splits in build paths.** **Fix:** hoist static finals. **Gain:** micro.
- [ ] **#100 `lib/screens/operator/operator_header.dart:49` — Header rebuilds at 4 Hz though only 2 booleans matter.** **Fix:** compare before `setState`. **Gain:** micro.

---

## Verified non-issues (don't waste time)

- **No `BackdropFilter`/blur stacking anywhere** — the glass UI is alpha fills + borders, so no GPU blur bomb.
- **Countdown ticks don't cross the IPC** — target epoch broadcasts once, TV ticks locally. Sound design.
- **Only 3 `Timer.periodic` in the whole app** (`tv_display_screen.dart:63` 1 s poll, `media_countdowns_deck.dart:94` 250 ms, `tv_countdown_render.dart:50` 200 ms).
- **Seeding is not a recurring cost** — `DatabaseSeeder.seedAll` only runs on a fresh DB (`PRAGMA user_version == 0`).

## Asset reality check

- `assets/` totals **312 MB**: `bible_strongs.db` 82.7 MB, `bible_translations.db` 97.7 MB, `sqlite_backups.zip` **47 MB (unused → delete, #34)**, `model_quantized.onnx` 33.8 MB, `bible_vectors.bin` 23.9 MB, `worship_songs.db` 21.4 MB.
- Fonts are **not** bundled — google_fonts fetches at runtime (#30).
