# JO — Specification

The authoritative spec for JO, a Godot 4.8 standalone chat companion for an 8-year-old
(Jace). This is the contract the code is built against; `UI_AI.md` is the living decision
log, `TODO.md` the working checklist. Where they disagree, this file wins.

---

## 1. Vision

JO is a warm, simple, beautiful conversational companion. It talks, shows artefacts
(images, music, links), and now listens. It is for a child: every interaction must be
calm, legible, forgiving, and free of machine noise. It must feel like a friend, not a
tool.

**The bar, without exception: nothing is "nice to have." Everything shipped must be
functional, elegant, tasteful and beautiful.** A feature that works but looks crude is
not done. A stub that "will be polished later" is not done.

---

## 2. Design laws

These are non-negotiable. Code that violates a law is fixed, not excused.

- **L1 — The core is sacred.** The message window, the composer, and the artefact panes
  are the product. Protect them above all.
- **L2 — English-only, i18n-driven.** Every user-facing string flows through `_tr()` +
  `locales/en.json`. No hardcoded display strings anywhere. Every referenced key exists.
- **L3 — No machine noise in the chat.** Tool calls, results, thinking, and errors never
  appear as chat bubbles. Errors live in the composer error strip; tooling lives in the
  Tools pane (gated by `JO_DEBUG`).
- **L4 — No debug/instrumentation in production.** UI testing uses `test/ui_harness.tscn`
  and its env hooks only. Never run an unreviewed bulk script against source.
- **L5 — One hover language.** Everything selectable shares one hover treatment (icons
  fade 50%→full; text/lists get a selection background; buttons lift on hover).
- **L6 — Themes redraw instantly.** Selecting a palette repaints the whole screen with
  that palette; no restart, no stale colours.
- **L7 — The browser is real.** In-app browsing renders with a real web engine
  (WebView), never a faked HTML→bbcode view.
- **L8 — Fail loud, never silent.** Missing required config, a dead mic, an unreachable
  transcription door — each surfaces a named, human error. Nothing fails quietly.
- **L9 — The voice loop is pure at its core.** VAD, the utterance FSM, and wake matching
  are clock-free, IO-free, testable logic; only the thin rider touches devices and
  network. Epoch-guarded roundtrips; stale answers never double-speak.
- **L10 — Config overrides, never replaces blindly.** Bundled defaults load first; `.jo`
  and `~/.jo` override. Folder refs resolve against the `.jo` home.
- **L11 — Nothing is nice-to-have.** Functional, elegant, tasteful, beautiful — or not
  shipped.

---

## 3. Architecture

- Standalone Godot app: `scenes/main.tscn` → `scripts/main_script.gd` → loads
  `scenes/ai_interface.tscn` + `scripts/ai_interface.gd` (the UI shell/coordinator).
- Domain modules are wired with explicit `preload` consts (the project does not resolve
  `class_name` in script scope): `ModelCapabilities`, `ComposerAttachments`,
  `ThinkingTags`, `MessageModel`, `CompletionSegments`, `ContextVars`, `ID3Reader`,
  `BubbleStyles`, `SplashIntro`, `ThemeManager`, `LocaleManager`, `ChatHistory`, and the
  voice family (`scripts/voice/`).
- `ai_interface.gd` is being decomposed into domain modules over time; new logic belongs
  in a module, not the shell, wherever a clean seam exists.

### Voice modules (`scripts/voice/`)
- `voice_vad.gd` — energy VAD (pure). Defaults open 0.12 / close 0.06 / min_speech 3 /
  silence_hold 48; precedence tune > measured floor > defaults.
- `voice_fsm.gd` — the utterance machine (pure): `Idle→Listen→Capture→Roundtrip→Speak`,
  barge-in, epoch-guarded roundtrips, 29 s window cap.
- `voice_wake.gd` — wake-word gate (pure): exact + phonetic (Soundex) token matching;
  default wake word "hey".
- `voice_stt.gd` — the OpenAI-compatible transcription door: multipart WAV POST to
  `/audio/transcriptions`, `{"text": …}` envelope, named fault taxonomy.
- `voice_capture.gd` — the device leg: mic open, frame polling, RMS meter, canonical
  mono-PCM16 WAV assembly. Degrades gracefully when no mic/permission.
- `voice_spectrum.gd` — the spectrum analyser Control (the action bar's face while
  listening).
- `voice_session.gd` — the rider: pumps VAD verdicts into the FSM, executes effects,
  wake-gates talk mode, surfaces levels/phase/transcript/faults.

---

## 4. Core patterns

- **Pure core, thin rider.** Decisions (VAD/FSM/wake) are pure; device/network work lives
  in the rider and the transport seam. Test the core without hardware.
- **Named faults, never laundered.** Errors carry their own words (status/code/message)
  and are classified transient-vs-truth; only transient families retry.
- **Epoch discipline.** Every transcription POST is stamped; a late answer for a stale
  epoch is ignored structurally.
- **i18n at the display boundary.** Handlers emit locale keys; the UI translates. Raw
  model prose never reaches the screen.
- **Theme manager as single source of truth.** Colours resolve through `theme_manager`;
  StyleBox factories read it, never hardcode.
- **Lazy, batched media.** Galleries decode on tab-select, in batches, with on-disk
  thumbnails; the big original is decoded once, ever.

---

## 5. Behaviour specifications

### 5.1 Chat / message window
- Roles `user | assistant | agent | tool | oops`; content `text | image | audio | data`.
- Bubbles animate in (fade + rise). User bubbles get a subtle background; assistant
  accent-tinted. Message actions: `⋮` left, `ⓘ` right, both 50% until hover.
- History restore is log-suppressed so replayed messages don't re-enter the log.
- **Introductions flow:** with the artefact viewer hidden, the chat centres as a ~half-width
  column on wide screens (full width on narrow), re-centring on rotation.

### 5.2 Composer
- Send button IS the avatar (circular stardust face): spins when busy, heartbeat-fades
  when empty, full when ready; doubles as STOP.
- Query failures raise a friendly modal (**Try again** / **Keep using JO**) and put the
  composer in its error state (red border, disabled field, send → ⚠); retry re-sends,
  dismiss keeps chatting. Voice/transcription errors still use the error strip (OK dismisses).
- Keyboard: Enter send, Shift+Enter newline, Ctrl+N new chat, Ctrl/Cmd+V paste image.
- **Settings → General → Keyboard: Device / On-screen.** "On-screen" hides the device
  keyboard and raises JO's built-in kid QWERTY on a tap of the prompt (send dismisses it).

### 5.3 Voice interaction
Two entry points, one pipeline (mic → VAD → FSM → OpenAI STT → message):

- **One-shot (🎙 speech icon, action bar):** press → Listen → Capture → Roundtrip → the
  transcript becomes a message through the normal send path. Explicit press; no wake word.
- **Talk (🗣 toggle, right of the action bar):** the mic stays open; each completed
  utterance is transcribed and, if it carries the wake word ("hey"), the remainder is
  sent as a message. Continuous, wake-gated, two-way.
- **While listening** the action bar becomes a **spectrum analyser** (live bars from the
  mic meter, palette-tinted, calm idle shimmer).
- **The avatar takes over:** in voice mode the composer and send button step aside; the
  stardust avatar flies to the top-middle of the chat window and grows to **300%**, then
  **animates for listening** (breathes with the mic level) **and speaking** (busy spin
  while a reply is in flight).
- **Barge-in:** talking over an in-flight answer cancels it and captures afresh
  (FSM `Speak → Capture` on a speech verdict, flushing playback).
- **ESC cancels voice mode** cleanly (stop mic, drop the toggle, restore the composer).
- **Transcription** uses the OpenAI format: multipart `file` (canonical mono-PCM16 WAV) +
  `model`, answered `{"text": …}`. The backend may not be ready; a dead door surfaces a
  named error in the error strip, never a crash or a silent drop.
- **Settings → Voice tab:** microphone device + **mic test** with a live level meter,
  wake word, speech/silence thresholds, barge-in, speak-replies, and the OpenAI-compatible
  transcription model / endpoint / API key. A permission note states JO only listens while
  you ask it to.

### 5.4 Artefact panes / viewer
- Tabs: **About** always present and first; one row, vertically aligned, faded until
  selected/hovered. Panes are full height, scroll only on overflow.
- **Gallery:** lazy (tab-select), skill-scoped (`<image>/<skill_id>`), on-disk thumbnails,
  batched, masonry, no constant redraw, hover effect.
- **Jukebox:** cover art with title overlaid on the art (top) and album (bottom); playlist
  rows 1.25em; play icon only on hover/playing; current playlist + an all-playlists tab.
- **Bookmarks:** hover background; clicking opens the page (lightbox / real browser).
- **Lightbox:** animates the image from thumbnail to centre; ESC / outside-click closes
  and reverses; works with mouse and touch.

### 5.5 Top bar & history
- Order: gear → `context.name` badge → 8px spacer → `context.title` → history icon.
  Clicking title or icon opens history; hovering the title shows `context.description`.
  No refresh-models icon, no vision icon.
- History cards: title 1.5em, description 1.25em, meta 1em; meta = relative age + always
  time + date if >7 days (left); stats (messages, tokens) right.

### 5.6 Skills, greetings, about
- Greetings are never hardcoded: `config.prompt.messages` + the skill's `greetings` when
  history is empty; a skill change re-triggers the greeting.
- About regenerates on skill change but is never blanked before the new one arrives
  (keep the old pane visible with a loading pulse).

### 5.7 Browser
- Real rendering via the WebView GDExtension (godot_wry). It renders as a native overlay
  (on top, X11), so the browser is laid out as a full pane/overlay accordingly.

### 5.8 Launch
- Start small and centred; animate to full screen once loaded. Window setup is not
  duplicated in `main_script`.

---

## 6. Theming & the hover system

- A set of palettes lives in settings (`theme` surface + `palette` accent); selecting one
  redraws the screen immediately.
- The hover language (L5) is shared: `bubble_styles.gd` owns `selection_bg` /
  `selection_styles` / `apply_row_selection`; the shell owns `_apply_hover_fade` for
  icons. Both read the palette, so the effect follows the theme.

---

## 7. Config & `.jo`

- Load order: bundled `defaults/default.json` first, then `.jo/default.json` (CWD) →
  `~/.jo` to override. Folder refs resolve against the `.jo` home. Fail fast on missing
  required settings. Saves go to the discovered user file (creating `.jo/default.json`).

---

## 8. i18n

- `_tr(key, args)` → `locale_manager.get_text` → `locales/en.json`. English-only. Every
  referenced key exists (grep-vs-json audit). Model-facing prompts stay English.

---

## 9. Testing

- No debug hooks in production. UI testing via `test/ui_harness.tscn` with env hooks
  (`JO_LOAD`, `JO_SHOT`, `JO_SHOT_PATH`, `JO_TAB`, `JO_DUMP`, `JO_URL`, `JO_LAUNCH_ANIM`).
- Harness forces X11 + maximised + 2.5× scale; screenshots are verified after each change.
- Throwaway probes live in `test/`, never in production scripts.

---

## 10. Taste (the aesthetic contract)

- **Calm.** Nothing flashes, stutters, or redraws without reason. Motion eases; nothing
  snaps.
- **Legible.** Type is sized for a child: generous, high-contrast, never cramped.
- **Uniform.** One hover language, one spacing rhythm, one palette source. Nothing looks
  bolted-on.
- **Forgiving.** Failures are named and human; the app recovers, never freezes or blanks.
- **Alive but never noisy.** The avatar breathes, the spectrum shimmers, dots think —
  motion expresses state, never decorates for its own sake.
- **Beautiful or not shipped.** Every pixel is intentional. If it isn't elegant, it
  isn't finished.