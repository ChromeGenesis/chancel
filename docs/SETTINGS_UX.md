# Settings UX contract

The settings window is a small workspace, not a dialog. These rules come from
current Windows/Android/Figma settings guidance (2025–2026) and are enforced in
`lib/widgets/settings/settings_content.dart`.

## Shell

- Fill the window but hold a readable measure: ~1150px wide max, ~800px tall,
  a ~250px navigation rail, and an ~800px content column. Do not stretch
  controls across a 1366px display.
- Rail shows all eight panes at once with title + subtitle; selected pane is
  tinted and outlined. Switching panes resets the scroll position.
- Sticky footer with Save/Cancel never covers a field.

## Content

- Group by intent, not by the service that owns the setting. Maximum 4–5
  decisions per group.
- Every group has a 15px sentence-case title and a plain-language description
  saying what changes and why. No ALL-CAPS 11px headings.
- Every field has a visible label above it. Placeholders are examples only,
  never the label. Input text is ≥14px.
- Every row has label + description + one control (`SettingsRow`). Toggles name
  the positive state, e.g. "Return to splash when idle" — never "Don't hide…".
- Helper text answers a decision question ("Fewer rows means bigger text from
  the back rows"), not "Manage this setting here". Minimum 12px, semantic
  `textSecondary`, never grey-on-grey.
- Disabled controls keep full text contrast and state the reason inline:
  "Correction is off. Flip the switch to configure." A faded 35%-opacity form
  with no explanation looks broken.

## Save model

- Immediate, reversible preferences (theme, mic, lines per slide) apply on
  change and say so in the footer.
- Interdependent fields (API provider/key, church giving link) use the
  explicit Save button and the unsaved state stays visible until saved.

## Terminology

- **Church Giving** is the congregation's tithes and offerings page. It is
  never a developer donation link, and its search keywords must not use
  “support” or “donation”. A future developer-support surface, if one is
  ever added, gets its own pane and its own explicit wording.
