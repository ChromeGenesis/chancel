# Schedule navigation & overlay countdowns — design notes

Two operator-experience decisions, the reasoning behind them, and where each is
enforced in code. Both are live in this build; the notes exist so the rules can
be reviewed without re-deriving them from the source.

---

## 1. What should clicking a scheduled song do while I'm in the Scriptures tab?

### The competing options

| Option | Appeal | Cost |
| --- | --- | --- |
| **A. Auto-switch workspace and select the item** | The operator sees the thing they just fired, and its tooling is right there | A production action silently changes the operator's *locus of attention*. Scroll position, search text, and the selected verse are gone; the arrow keys now mean something different (translation traversal vs. slide advance). During a live service that is the most expensive state to lose. |
| **B. Push live, never move the UI** | Blind-repeatable: pressing cue 1, 2, 3 down the tray is the same gesture every time, regardless of workspace | The workspace has no idea what is on air, so its own tooling is aimed at the wrong item. This was a real defect here: after a cued song, `→` did nothing until the operator re-picked the song by hand, because slide transport was keyed off the shelf selection instead of the live slide. |

### What comparable tools do

Presentation and broadcast software separates *selection* from *take*:

- **Video switchers (PVW/PGM buses)** keep "which item is staged" and "what is
  on air" as two different pieces of state with an explicit take (`Cut`/`Auto`).
  Choosing a source never changes what the operator is looking at.
- **Presentation apps** let you jump the live output straight from a playlist or
  presenter thumbnail while the editing surface stays where it is.
- **Worship apps** have the same shape: the library/set list is a browsing
  surface, and pushing an item live does not re-select the panel you are on.

The consistent industry norm is: **the take action never navigates the UI.**
Apps that *do* follow usually limit it to the item's own selection/highlight,
not a screen change.

### Recommendation: fire live, follow silently, reveal on demand

Three tiers, each doing one job:

1. **Take — click the cue.** Always goes on air immediately. Never changes the
   workspace. This is the property that makes a run-sheet safe to work blind:
   the gesture is identical on every workspace, at every point in the service.
2. **Silent context sync.** Workspace *selection* follows the live item, so
   whatever tooling the operator opens next is already pointed at what is on
   air. This is a highlight, not a screen change — the verse pane already
   behaved this way; the song shelf now does too. Two escape hatches keep it
   honest:
   - a hand-picked selection **pins** the shelf (arming the *next* song for a
     transition must not be undone by the next cue), and
   - slide transport is driven by the **live** slide, not the shelf, so a pinned
     or stale shelf never breaks `→`/Page Down.
3. **Reveal — explicit, one action.** `F7`, or the small "open in its
   workspace" affordance on a live cue row, takes the operator to the live
   item's workspace *and* selects it. Opt-in navigation, one keystroke, no
   guessing.

### Why not auto-switch

- **Two gestures fight.** Firing a cue and changing what the keyboard means
  are different intents; combining them means the operator cannot express
  either one precisely.
- **Repeat-fire is normal.** Next-slide, next-cue, and "go back" all happen in
  bursts. A screen change between them costs re-orientation at the exact moment
  the operator has none to spare.
- **The schedule is always visible** in the sidebar on every workspace, so
  navigation was never needed to *find* the cue — which is the only argument
  auto-switching had.
- **Recoverability.** A misinterpreted cue is fixed by firing the right one.
  A mis-timed workspace switch mid-sentence is fixed by finding your place
  again, live.

### Rules by cue type

| Cue fired | On air | Workspace | Shelf / selection |
| --- | --- | --- | --- |
| Scripture | verse pushed | unchanged | verse pane navigates to the live reference |
| Song | first slide pushed | unchanged | shelf selects the live song (unless pinned by hand) |
| Countdown | full-screen, or corner overlay if `countdownOverlay` | unchanged | deck shows its live transport |
| Media / splash / alert / stage cue | pushed | unchanged | — |

Getting to the item's own tooling is always `F7` (or the live row's reveal
affordance) — never a side effect of firing.

### Where it lives

- [`lib/screens/operator_screen.dart`](../lib/screens/operator_screen.dart) —
  `_syncWorkspaceToLiveSong`, `shouldFollowLiveSong`, `_advanceSongSlide`,
  `_revealLiveItemInWorkspace` (F7).
- [`lib/screens/operator/sidebar/schedule_tray.dart`](../lib/screens/operator/sidebar/schedule_tray.dart)
  and [`cue_tile.dart`](../lib/screens/operator/sidebar/cue_tile.dart) — the
  live row's reveal affordance; tap still fires.
- Tests: [`test/schedule_verse_navigation_test.dart`](../test/schedule_verse_navigation_test.dart).

---

## 2. Overlay countdowns that run alongside live content

### Model: the timer is orthogonal to the slide

The full-screen countdown is a **content type** — it replaces the verse. An
overlay must not, so it cannot live in that slot: it is its own field on
`DisplayState`, serialized unconditionally (the content payload is otherwise
trimmed per content type, which would have killed the timer on the next slide).

That single decision buys the whole feature:

- it survives every transition — verse → verse → song → media → splash;
- it survives projector restarts, broadcasts, previews and app relaunch,
  because it rides in the state that already gets persisted and pushed;
- blackout still wins: `isBlack` returns before the projector paints anything,
  so "kill the output" kills the overlay too.

Two scopes, one field:

| Scope | Bound to | Lifetime |
| --- | --- | --- |
| **Persistent / global** (`boundContentKey == ''`) | nothing | until stopped — pre-service clock, sermon pacing |
| **Item-specific** | one scripture, song slide, photo or video via `DisplayState.contentKey` | released the instant that item leaves the air |

Item binding is a *content key*, not a widget or an index: re-pushing the same
verse in another translation keeps its timer, while advancing a song slide
releases it. Content-type / theme / standby commits do not disturb it.

### Layout rules (why nothing on the slide changes)

1. **Separate layer, corner only.** The overlay is a sibling of the content slot
   in the projector's `Stack`. It is never a parent or child of the content
   column, so the padding, `FittedBox` fit, 1680 px content cap and per-content
   font scaling are bit-for-bit identical with and without a timer.
2. **Corners, never center.** Scripture text, lyrics and the countdown ring own
   the middle band. Docking is limited to the four corners — overlay margin,
   where the projector reserves empty padding anyway. `topRight` is the default:
   clear of the lower-third band the alert ticker uses, and the operator can
   cycle corners when a slide's own composition wants a different one.
3. **Ticker exclusion.** A bottom-docked timer is lifted by the ticker's height
   while an alert is on air, so two overlays never fight for one band.
4. **Legibility over any slide.** Scrim panel by default (translucent black +
   hairline border + text shadow) so digits read over a full-bleed photo or a
   pale lyric slide; `Digits Only` is offered for operators who want the timer
   to read as part of the slide. Digits are sized from the **short screen side**
   (≈5.2 %, clamped 22–104 px) so a 720p feed and a 4K projector get the same
   proportional clock, plus a progress rail for at-a-glance "how much is left".
5. **One tick, and it stops.** `CountdownTicker` — one heartbeat for the
   full-screen countdown, the corner overlay and the operator's docked card, so
   a paused or finished clock behaves identically on the wall and on the card
   that governs it — rebuilds only its own subtree, only when the rendered
   digits change, and cancels itself when a non-count-up timer finishes. An
   idle overlay costs nothing for the rest of the service.
6. **The confidence monitor tells the truth.** The monitor pane and the
   fullscreen preview render the same overlay widget in the same corner, so an
   operator cannot be surprised by a timer that is (or isn't) on the wall.

### Operator surfaces

Every action states itself; there is no delivery *mode* to select first.

- **Card tap** (Service Deck → Countdowns → any preset) broadcasts full-screen.
  The same is true of the editor's broadcast button.
- **Dock icon** on the card starts that preset as a persistent corner timer and
  leaves the slide up. Scoping is deliberately *not* a choice made up front.
- **The card footer is a control bar, not a caption.** No "Click to
  Broadcast" / "Broadcasting Now" / "Docked" text: the card's own highlight,
  its DOCKED tag and its live digits already answer "is this on air?", so the
  row is given over to comfortably sized icon actions instead.
- **The docked card becomes its own transport**: its header shows live
  remaining time and its footer swaps the dock action for pause/resume, ±1 m,
  edit and stop, with corner, style and bind/persistent behind one overflow
  menu. Edit stays in place while a timer runs — the card that is on air is
  the one an operator needs to fix mid-service. Nothing is inserted above the
  grid, so starting or stopping a timer never moves the cards under the
  operator's cursor.
- **Bind to this item** warns and stays persistent when nothing is on air to
  bind to — binding to an empty content key would otherwise make the timer
  vanish silently on the next slide.
- **Dock to overlay**, on a live full-screen countdown's transport: moves the
  clock the congregation is already watching into the corner *and* hands back
  the verse/song it displaced (one action instead of three). A paused countdown
  is docked paused, holding the same remainder.
- **Schedule cues** carry `countdownOverlay: true` (corner instead of
  full-screen) and `countdownBindItem: true` (scope it to what is on air); the
  tray's live badge follows the overlay, so a cue delivered this way still reads
  as live. Delivery reads those payload flags, and `test/overlay_timer_test.dart`
  drives a cue through them — but nothing in the UI *writes* them yet, so a cue
  can only be delivered this way if it arrived with them set (an imported plan).
  Authoring them is still open: the natural home is the cue editor, or dragging
  a running corner timer onto the tray.
- **Blackout** hides it; **F4 splash** and content transitions do not.

- [`lib/models/countdown_models.dart`](../lib/models/countdown_models.dart) —
  `OverlayTimer`, `OverlayCorner`, `OverlayTimerStyle`, and the shared
  transport maths (`liveRemainingSeconds`, `countdownTargetEpochMs`,
  `toggledCountdownTransport`, `nudgedCountdownTransport`) that the overlay and
  the full-screen countdown both run through.
- [`lib/models/display_models.dart`](../lib/models/display_models.dart) —
  `overlayTimer`, `contentKey`.
- [`lib/services/display_sync.dart`](../lib/services/display_sync.dart) —
  start/stop/adjust/bind/corner + `demoteCountdownToOverlay`, the
  `_restoreDisplaced` hand-back both full-frame takeovers share, and the
  `_reconcileOverlay` release rule.
- [`lib/screens/tv/tv_overlay_timer.dart`](../lib/screens/tv/tv_overlay_timer.dart)
  — the projector/preview renderer; `TvOverlayTimer.bottomInsetFor` is the one
  place that knows how far a bottom-docked timer must clear the alert ticker.
- [`lib/widgets/shared/countdown_ticker.dart`](../lib/widgets/shared/countdown_ticker.dart)
  — the 1 Hz heartbeat shared by the full-screen renderer, the corner overlay
  and the operator's docked card.
- [`lib/screens/operator/media/countdown_preset_card.dart`](../lib/screens/operator/media/countdown_preset_card.dart)
  — the docked card's transport (its footer, overflow menu and live digits).
- Tests: [`test/overlay_timer_test.dart`](../test/overlay_timer_test.dart) —
  scope lifetimes, transport, cue delivery, serialization/blackout lifetime,
  and the two projector guarantees (content rect identical with/without a
  timer; digits ≥30 px at 720p, ≥45 px at 1080p, ≥90 px at 4K).
