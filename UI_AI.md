# JO — UI / AI Design Decisions

Living record of every design decision made for the JO chat app (Godot 4.8, standalone).
Organized by area. Marked **[PENDING]** where a directive is agreed but not yet implemented.

---

## R. Requirements & Design Rules (the contract)

These are the authoritative rules the codebase must respect. Every section below is a
decision that serves these rules. When code and a rule disagree, the rule wins — fix the
code. Rule IDs (`R#`) are used by the audit in §18.

### R1. Core product is sacred
- **R1.1** The message window (chat), the composer, and the artefact panes are the critical
  core. Optimise and protect these three first; everything else is support.
- **R1.2** The app is for an 8-year-old (Jace). Simple, warm, robust. Never show raw
  tooling/debug noise in the chat.

### R2. English-only, i18n-driven
- **R2.1** Every user-facing string goes through `_tr()` + `locales/en.json`. No hardcoded
  display strings anywhere — window title, tab labels, tooltips, status, errors, placeholders.
- **R2.2** Every `_tr("...")` key referenced in code must exist in `en.json` (grep-vs-json audit).
- **R2.3** English-only: no Spanish locale branch, no Spanish UI strings, no Spanish
  language-forcing in the handler. Model-facing prompts may stay English.

### R3. No debug/instrumentation in production
- **R3.1** No debug hooks, timing instrumentation, or `JO_SHOT`/`JO_LOAD` plumbing inside
  production scripts. UI testing uses `test/ui_harness.tscn` only (env hooks
  `JO_LOAD`/`JO_SHOT`/`JO_SHOT_PATH`/`JO_TAB`/`JO_DUMP`/`JO_URL`/`JO_LAUNCH_ANIM`).
- **R3.2** Never run an unreviewed bulk script against source; show diffs first.

### R4. Chat & message window
- **R4.1** Tool calls, results, and thinking NEVER appear in chat — they go to the Tools pane
  (debug log, gated by `JO_DEBUG`).
- **R4.2** Errors go to the composer error strip (`error_strip`/`error_label`), never chat bubbles.
- **R4.3** Bubbles animate in (fade + rise). User bubbles get a subtle bg; assistant accent-tinted.
- **R4.4** Message actions: `⋮` menu left-aligned with text, `ⓘ` info on the right; both 50%
  opacity until hover (see R8).

### R5. Composer
- **R5.1** Send button IS the avatar (circular stardust face): spins when busy, heartbeat-fades
  when empty, full when ready. Doubles as STOP (busy + empty → cancel).
- **R5.2** Composer errors replace the action icons with the error strip; OK dismisses.

### R6. Artefact panes / viewer
- **R6.1** Tabs: **About is always present and always FIRST** in tab order, no icon, i18n
  uppercase "About" (`ui.tab_about`). One row, vertically aligned, faded (50%) until
  selected/hovered.
- **R6.2** Panes are full viewport height, scroll only on overflow (`size_flags_vertical = 3`).
- **R6.3** Gallery: lazy-load only when the tab is selected; ONLY the active skill's images
  (`<image>/<skill_id>`), never the whole tree; small on-disk thumbnails (`.jo/Pictures/.thumbs`);
  batched build; masonry; must NOT fade/redraw constantly; hover effect (R8).
- **R6.4** Jukebox: cover art with **title overlaid on the art at TOP, album at BOTTOM**;
  playlist rows 1.25em; play icon only on hover/playing; current playlist (skill and/or chat)
  + an adjacent "all playlists" tab for selection. Same pattern for images.
- **R6.5** Bookmarks: hover background (R8); clicking opens the page in the lightbox/browser.
- **R6.6** Lightbox: animates the image from thumbnail to centre; ESC or outside-click closes
  and REVERSES the animation; must work with mouse, not just touch.
- **R6.7** Skills dropdown lives on the TOP ROW, not the artefact pane.
- **R6.8** Chat media hidden while the viewer is open; shown in the artefact tab; shown in chat
  when the viewer is closed.

### R7. Top bar & history
- **R7.1** Top bar order: gear (config) → `context.name` badge → 8px spacer → `context.title`
  → history icon. Clicking the title OR the icon opens the history selector. Hovering the title
  shows `context.description`. NO refresh-models icon, NO vision icon.
- **R7.2** History/context cards are bigger: title 1.5em, description 1.25em, meta 1em. Meta =
  relative age (mins/hrs/days) + always time + date if >7 days, on the LEFT. Stats (message
  count, # tokens) on the RIGHT.

### R8. Global hover / selection system
- **R8.1** Icons are 50% opaque until hover.
- **R8.2** Text/lists get a "selection bg" on hover.
- **R8.3** Buttons have the hover effect everywhere.
- **R8.4** Everything selectable shares the same hover effect (one shared style, not per-widget).

### R9. Themes / palettes
- **R9.1** A set of palettes/themes lives in settings. Selecting one immediately redraws the
  screen with that palette (no restart, no stale colours).

### R10. Browser must be real
- **R10.1** The in-app browser is a PROPER web browser (real HTML/CSS/JS rendering via a
  WebView GDExtension), NOT a faked HTML→bbcode renderer.
- **R10.2** godot_wry renders as a native OVERLAY (on top, cannot be occluded, X11 only) — the
  browser must be laid out as a full pane/overlay accordingly.

### R11. Config / `.jo` scheme
- **R11.1** Load order: bundled `defaults/default.json` FIRST, then `.jo/default.json` (CWD) →
  `~/.jo` to OVERRIDE. Folder refs resolve relative to the `.jo` home. Fail fast on missing
  required settings.
- **R11.2** No hardcoded display strings sourced from config defaults (window title from
  `context.name` / project name).

### R12. Skills, greetings, about
- **R12.1** Greetings are NEVER a hardcoded message: start from `config.prompt.messages`,
  append the skill's `greetings` when history is empty; a skill change re-triggers the greeting.
- **R12.2** About regenerates on skill change but must NOT be blanked before the new one arrives
  (keep the old one visible with a loading effect/animation).

### R13. Launch
- **R13.1** The app starts small/centred ("minimized") and animates to full screen once loaded.
- **R13.2** Window setup must not be duplicated / smell in `main_script`.

### R14. Code quality
- **R14.1** Do NOT recreate deleted `doc`/context classes; persistence stubs stay `pass`.
- **R14.2** God-class decomposition continues (`ai_interface.gd` → domain modules), wired with
  explicit `preload` consts (not `class_name` globals).
- **R14.3** Naming per §9 (snake_case files, PascalCase classes, verb-first functions).

### R15. Working agreements (process)
- **R15.1** Never disturb the agent loop while refactoring (approved scope: safe removal only).
- **R15.2** Show working milestones (harness-verified) instead of going quiet; keep replies
  short; act instead of deliberating.
- **R15.3** Never leave debug hooks behind; if found, they are not intentional — remove them.

---

## 0. Product priorities

- **The message window (chat), the composer, and the artefact panes are the critical core product.** Everything else is support. Optimize and protect these three first.
- The app is for an 8-year-old (Jace). Keep it simple, warm, and robust; never show raw tooling/debug noise in the chat.
- **English-only.** Spanish is being removed (locale, AI language-forcing, Spanish UI strings). **[PENDING]**
- **No hard-coded user-facing text — everything goes through i18n** (`_tr()` + `locales/en.json`). **[PENDING audit]**

---

## 1. Architecture & modules

- Standalone Godot app: `scenes/main.tscn` → `scripts/main_script.gd` → loads `scenes/ai_interface.tscn` + `scripts/ai_interface.gd`.
- Renames (git mv, refs updated): `ui_plugin.gd` → `ai_interface.gd`; `plugin_ui.tscn` → `ai_interface.tscn`.
- `ai_interface.gd` is the UI shell/coordinator. It was a ~5,100-line god class; it is being decomposed into domain modules (see §12).
- New modules are wired with **explicit `preload` consts**, not `class_name` globals (the project does not resolve `class_name` in script scope):
  `ModelCapabilities`, `ComposerAttachments`, `ThinkingTags`, `MessageModel`, `CompletionSegments`, `ContextVars`, `ID3Reader`, `BubbleStyles`, `SplashIntro`.
- Surviving extracted modules: `message_model.gd`, `completion_segments.gd`, `thinking_tags.gd`, `dotted_line.gd`, `splash_intro.gd`, `bubble_styles.gd`, `stardust_avatar.gd`, `chat_history.gd`, `locale_manager.gd`, `theme_manager.gd`.
- `editor_tools.gd` and `agent_local_fallback.gd` were **deleted** (they were always null in JO; every call site was a null-guarded no-op). The agent loop was kept intact; its editor-tool hooks were collapsed to no-op/false/empty paths.

### Decomposition plan (phased, in progress)
Target: `app_shell.gd` (thin) + `chat/` (chat_renderer, bubble_styles, conversation_scroll), `composer/` (composer_input, attachments), `viewer/` (artefact_viewer, gallery_masonry, jukebox_player), `sessions/` (session_store, session_panel), `flow/` (request_status, skill_bootstrap). `ai_model_handler.gd` → `model_client.gd` + `agent_loop.gd`. `config_dialog.gd` → per-tab builders. Done so far: `bubble_styles.gd`, `splash_intro.gd`.

**LANDED 2026-12-22 — the handler decomposition.** `ai_model_handler.gd` (1,920 lines,
112 functions) is now a ~430-line thin coordinator plus seven cohesive modules under
`scripts/model/`: `model_client.gd` (HTTP mechanics + extraction statics), `model_eval.gd`
(response evaluation + failure vocabulary), `model_messages.gd` (conversation building +
provider transforms), `model_text.gd` (display sanitising + response heuristics),
`model_prompts.gd` (prompt layers + bootstrap context), `agent_loop.gd` (the `_agent_*`
state machine), `model_sampler.gd` (isolated structured sampling). The frozen public
contract survived verbatim: 11 signals, every lifecycle method, and the `http_request`
handle `jo_flow_probe` connects to. Equivalence discipline: bodies moved transcript-checked
and VERBATIM (the dormant editor-tool husk inside the loop untouched; dead-but-preserved
state noted at its last home); a function-inventory diff proved all 112 old functions
accounted for; verification = `test/model_refactor_probe.gd` (78 checks: compile gate,
frozen surface, pure-static behaviour, offline policy path) + the full probe battery green
+ a LIVE flow probe completing a real query end-to-end through the new wiring. One
deliberate drop: the one-line `_content_has_degenerate_repetition` wrapper (call sites use
`ModelText.has_degenerate_repetition` directly). Pre-refactor backup kept at
`/tmp/opencode/ai_model_handler.backup.gd` until declared safe to remove.

---

## 2. Message model (canonical taxonomy)

- **Roles:** `user | assistant | agent | tool | oops`.
- **Content types:** `text | image | audio | data`.
- Tool calls/results are stored canonically as `role=tool` with the payload in a `{"type":"data","text":...}` envelope.
- `MessageModel` owns the taxonomy + envelopes + `split_completion_entries` + `conversation_payload`. Log entries are built via `MessageModel.make_entry(role, content_envelope, seq)`.
- `CompletionSegments` is **pure** parsing (body / thinking / tool_calls / tool_results / code). It is UI-free and editor-free (the old `set_tool_hooks` injection was removed). The chat renders body/code; thinking + tool segments are routed to the debug log, never the chat text.

---

## 3. Chat / message window

- **Tool calls, results, and thinking NEVER appear in the main chat.** They go to the Tools pane (debug log), which accumulates across all usages and is off by default unless `JO_DEBUG=true`.
- **Errors/stall messages are not shown in chat bubbles.** Errors live in the **error strip** (action bar) above the composer (`error_strip` / `error_label` / `error_ok_button`). Successful responses retire error panels.
- Handler stall messages are short prose (no `_compose_agent_output()` dumps in the chat).
- Bubbles: backgrounds are optional (setting `bubble_backgrounds`); default is a bare bubble. User bubbles get a subtle bg + tiny bevel. Assistant bubbles are accent-tinted. Bubble text is 90% width tier; media bubbles use a width tier (`_bubble_width_fraction`).
- Messages animate in (fade + rise 24px, 0.22s).
- Role labels shown only when `show_message_names` is on.
- Agent messages: a faint **dotted separator** (shared `dotted_line.gd`), then the agent name badge, then content.
- Bottom-anchored chat via a `TopSpacer` first-child (collapses when messages overflow). Scroll follows only when the user is at the bottom (`_follow_chat_scroll`), with a retry timer (`_on_scroll_retry_tick`, max 16 ticks).
- Message actions: kebab menu (copy / delete / 👍 / 👎), retry button on errors.
- History restore is log-suppressed (`_log_suppressed`) so replayed messages don't re-enter `_conversation_log`.

---

## 4. Composer

- Prompt editor + send button + attach (file/image) + autocomplete + slash commands.
- **Send button IS the avatar:** a circular 56px button hosting the `StardustAvatar` stardust face (not an arrow icon).
  - **Spin when busy:** the whole stardust face rotates (~2.6 rad/s target, eased in/out) while a request is in flight; eases back upright (nearest full turn) when idle.
  - **Heartbeat fade when empty:** a `_heartbeat` factor eases to 0 when the composer is empty (`idle` mood) — twinkle/wobble/pupil-drift fade to a still, faint face; returns to full when text is present (`ready`); full while `busy`.
  - Moods: `idle` / `ready` / `busy`.
- Attachments: chips with preview (image) or 📎 name; clipboard image paste (requires vision); duplicate guard; cleared on send.
- Autocomplete: `@` mentions (mention_resolver) + `/` slash commands (composer_commands); arrow/enter/tab/escape handling; category headers.
- Slash commands: help, clear, new, history, skill, context, models.
- Composer errors replace the action icons/pole with the error strip; OK dismisses.

---

## 5. Artefact panes / viewer

- Right-hand viewer with tabs: **Gallery / Jukebox / Links / Tools / about**. Tabs hide when <2 panes have data.
- **No per-pane title/eyebrow labels** — the tab already shows the pane name (removed `GalleryHeader`/`JukeboxHeader`/`LinksHeader`).
- **Panes are full viewport height and scroll only when content overflows.** Every artefact pane + inner scroll container must be `size_flags_vertical = SIZE_EXPAND_FILL` (value **3**), or they collapse to `custom_minimum_size` and show phantom scrollbars. (Godot `SizeFlags`: SHRINK_BEGIN=0, SHRINK_CENTER=4, SHRINK_END=8, FILL=1, EXPAND=2, **EXPAND_FILL=3**.)
- Chat media is hidden when the viewer is open (it lives in the artefact panes).
- **Gallery — masonry/flow:** images drop into the currently-shortest column; each thumbnail keeps the image aspect (variable heights); column count follows available width (2/3/4). Re-lays-out (debounced 0.15s) when the pane width settles, because thumbnails are sized at build time.
- **Lightbox — animated, not a hard cut:** clicking a thumbnail flies the image from its thumbnail rect into its centered full-view footprint over ~1s (backdrop fades in over 0.5s); closing is a quick fade + shrink. Target rect computed for `KEEP_ASPECT_CENTERED`.
- **Jukebox:**
  - Cover-art **stage** (132px, clipped) with the **ID3 title + album overlaid on the art** (bottom band, semi-transparent) — NOT on a separate line.
  - Transport: ⏮ ▶ ⏭  + scrubber. ⏮/⏭ autoplay; end-of-track autoplays next.
  - **Playlist:** compact rows (small padding, 12px font) so the top-10 fits **without scrollbars**. Each row has a **▶ play button** (loads + plays) and a **title button** that only previews (loads cover + ID3, no autoplay).
  - `STRETCH_KEEP_ASPECT_COVERED` art must be clipped (`stage.clip_contents = true`) or it spills over the rows below.
- Skill frontmatter drives viewer content: `images`/`audio` (rank 1), `bookmarks` (Links), `about` (markdown pane), `model` (provider/model selection).
- Working agent `tmp/jo.json` holds `context` (name, splash, about, folders, active_skill) + `history`.

---

## 6. Splash / intro

- Splash image + music play at startup and **fade out only "once settled"** = when the greeting appears. Safety nets so it never sticks: bootstrap drain, query failure, about-only path (1.2s delay), and an 8s safety-net timer. Idempotent (`_settle_intro`).
- Splash **peaks at 50% opacity** (`PEAK_ALPHA`), circular clip (`shaders/splash_circle.gdshader`), ~75% of the min viewport dimension.
- **Shader fix (critical):** in Godot 4, `fragment()`'s `COLOR` input already equals `texture × modulate`. The old shader did `COLOR = texture(TEXTURE,UV) * mask`, which **discards modulate** and broke the fade (image appeared at 100%). Fixed to build on `COLOR`: `COLOR = COLOR * (1.0 - smoothstep(...))`.
- Splash extracted to `scripts/splash_intro.gd` (RefCounted, host-driven). Settings: `splash_image` (explicit path override), `splash_audio` (explicit mp3 override), `splash_mute` (skip music). Config dialog has a **Splash** tab (image picker, mp3 picker, mute toggle).
- Image source: `splash_image` setting → else scan `<images>/splash` + `res://splash` (random) → else legacy `splash.png/jpg/webp`.

---

## 7. Theming & styling

- Theme-driven colours: defaults in `ai_interface.gd`, overridden from config `themes` by `_apply_theme()` via `theme_manager` (`col(key, fallback)`). `COLOR_USER_ACCENT`, `COLOR_ASSISTANT_ACCENT`, `COLOR_STATUS_ACCENT`, `COLOR_ERROR_ACCENT`, `COLOR_MUTED_TEXT`, `COLOR_BODY_TEXT`.
- `bubble_styles.gd` holds the StyleBox/theme factories (pure-ish: reads config + theme_manager, owns no nodes). Wired via `setup(config_manager, theme_manager, translate_callable)`.
- **Dotted separators share one style** (`dotted_line.gd`: DOT_RADIUS 1.5, GAP 5, alpha 0.16, height 3) so the chat-side and viewer-side lines align across the split. The chat `HeaderDivider` was changed from a solid ColorRect to the shared dotted Control; a `ConversationMargin` (8px) was inserted so both panes inset equally; both headers are fixed 48px so the two dotted lines sit at the same level.
- `OS.low_processor_usage_mode` is **disabled** (it stalled tweens — the splash never faded). Tradeoff accepted: more idle CPU for working animations.
- Load-time fix: `_refresh_viewer_tabs` used to re-style/re-layout all tabs every refresh (3× at startup ≈ 7-8s); fixed by reusing a per-button StyleBoxFlat (never mutate shared theme styleboxes).

---

## 8. i18n / locale

- All user-facing text goes through `_tr(key, args)` → `locale_manager.get_text` → `locales/en.json`. **Audit rule:** every `_tr("...")` key in code must exist in `en.json` (verified by a grep-vs-json audit).
- `locales/es.json` removed; English-only. `locale_manager` falls back to `en` when the resolved locale file is missing.
- **Remove Spanish [PENDING]:** `locale_manager` es branches (`resolve_locale_code`, `_detect_system_locale`), config_dialog `ui_language` "es" option, and the handler's Spanish forcing (`_active_user_language` default `"es"`, `_language_hint_suffix()` Spanish branch, Spanish agent nudges/status strings) must become English-only.
- **No hard-coded UI text [PENDING audit]:** user-facing strings (tooltips, labels, status messages, jukebox/gallery buttons, errors, placeholders) belong in `en.json` + `_tr()`, not inline.
- Locale keys were renamed `ui.agent_*` → `ui.AI_*` (`ui.status_AI_step`, `ui.AI_step_updated`, `ui.AI_paused_status`, `ui.AI_paused_placeholder`, `ui.AI_working`, `ui.status_AI_replaced`); code call sites updated to match.

---

## 9. Naming convention (agreed)

- **Files:** `snake_case` domain nouns, one domain per file (`chat_renderer.gd`, `session_store.gd`). Modules are `RefCounted` or `Control`, never mixed.
- **Classes:** `class_name` PascalCase == file (`ChatRenderer`, `SplashIntro`). Wire with explicit `preload` consts (class_name doesn't resolve in script scope here).
- **Functions:** verb-first. Factories `make_*`/`build_*` (return a node); renderers `refresh_*`/`render_*`; event handlers `on_*`; mutators `set_*`; queries `get_*`/`is_*`/`has_*`; `_` prefix = module-private.
- **Variables:** state nouns; bools `is_*`/`has_*`/`can_*`; caches `_last_*`; `@onready` node handles keep `_` + domain noun.
- **Signals:** event nouns / past tense on the emitter (`query_completed`); `on_*` only on the listener side.
- **Constants:** UPPER_SNAKE.

---

## 10. Testing / harness

- **Debug/instrumentation code is NEVER injected into production scripts.** UI testing uses `test/ui_harness.tscn` with env vars: `JO_LOAD` (history), `JO_SHOT` (delay ms), `JO_SHOT_PATH` (output png), and `JO_TAB` (select an artefact tab before shooting — added this session).
- Harness forces `GDK_BACKEND=x11` on Linux with a DISPLAY, maximizes, and sets `content_scale_factor = 2.5` to match the standalone app.
- App runs via `/home/me/bin/godot --path .`. Harness: `godot --path . res://test/ui_harness.tscn`.
- Throwaway probes live in `test/` (e.g. `jo_avatar_probe.gd`, `jo_probe_layout.tscn`) — same sanctioned pattern, not production code.
- Buffer/verify with harness screenshots in `/tmp/opencode/*.png` after each change.

---

## 11. Godot gotchas learned (do not re-learn the hard way)

- **Shader `COLOR`:** in `fragment()`, `COLOR` input = texture × modulate. Overwriting it with the raw texture drops modulate (breaks fades/tints). Always build on `COLOR`.
- **`SizeFlags` values:** SHRINK_BEGIN=0, SHRINK_CENTER=4, SHRINK_END=8, FILL=1, EXPAND=2, **EXPAND_FILL=3**. A child stuck at `custom_minimum_size` with a phantom scrollbar usually means its parent pane isn't EXPAND_FILL.
- **ScrollContainer `ScrollMode`:** vertical `1` = automatic (scrollbar only when needed).
- **`STRETCH_KEEP_ASPECT_COVERED`** overflows the control rect — clip the parent (`clip_contents = true`) or it paints over siblings.
- **SceneTreeTimer has no `stop()`** — use an idempotent guard instead.
- **`String(x)`** has no constructor for Dictionary/Array/Object — guard types before converting (open bug: greeting path `Nonexistent 'String' constructor` in `_build_system_prompt_layers`).
- **No global `isnan()`** in this build — NaN guards must be written as `v != v` (hit while building `tooling_schema.gd`).
- **`"…%s" % some_array` expands the array as the format-argument LIST**, it does not stringify it — wrap (`% [str(arr)]`) when printing an array into a label (probe labels silently lost their content otherwise).
- **Mini-YAML truncates colon-bearing scalars at parse time** (`split(":")` keeps only the middle segment) — e.g. `handler: res://x.gd#fn` arrives as just `res`. Parser law is enforced by the parser itself; validate references colon-free.
- **An aborted typed GDScript call returns the type's DEFAULT, not null** (4.8): a runtime error inside a `-> Dictionary` function yields `{}`, indistinguishable from a deliberate empty return; only untyped/Variant returns yield `null`. Null-checks alone cannot trap typed aborts — schema conformance is the safety net (hit while building the tooling handler trap).
- **Runtime faults abort the call stack uniformly** (verified): OOB array reads and null-base method calls alike unwind mid-function. Whether the caller sees `null` or `{}` is decided solely by the **return type's default** (untyped/Variant → null; `Dictionary` → `{}`), never by the fault kind.
- **`String.capitalize()` in this build is TITLE-CASE** — `"train love".capitalize()` → `"Train Love"`, not `"Train love"` (docs say first-char-only; empirics win). Skill labels (`_humanize_skill_name`) and the tooling catalog's `humanize_id` share the expression, so they agree by construction — encode the quirk in test expectations, don't fight it.
- **`transform_messages_for_provider` SILENTLY DROPS id-less `role="tool"` messages** (`model_messages.gd`: empty `tool_call_id` → skipped) — anything riding the tool-role channel must carry an id or never reaches the provider. Tooling envelopes therefore always leave `tooling_routes.to_message()` with a correlation id; probe-proven against the real transform (not a stub). Discovered while building the routing machinery (2026-12-22).

---

## 12. Open bugs / pending work

- **[BUG]** Greeting/bootstrap crashes: `Nonexistent 'String' constructor` in `ai_model_handler.gd _build_system_prompt_layers` (backtrace via `_run_skill_call` → `query_provider`). `build_context`, `get_skills_catalog_prompt`, `get_active_skill_content` all return String — the offending `String(...)` call is still unlocated. Blocks the message window; fix first.
- **[PENDING]** Remove Spanish (locale + handler language-forcing + Spanish strings).
- **[PENDING]** i18n audit: move hard-coded user-facing text into `en.json` + `_tr()`.
- **[DONE 2026-12-22]** `ai_model_handler.gd` decomposed into `scripts/model/*` + thin coordinator (§1). Remaining god-class work is `ai_interface.gd` itself: phases 1-2 pending (gallery_masonry, jukebox_player, session_store, composer_input, conversation_scroll).
- **[NOTE]** `ai_interface.gd` was destroyed by a buggy bulk script this session and rebuilt (~3,900 lines) from the surviving head + old git base + modules + context. It boots clean and renders, but is a reconstruction — behaviour parity (greeting, about pane, skills dropdown, viewer tabs) still needs verification. **Rule adopted: never run an unreviewed bulk script against source; show diffs first.**
- `tmp/jo.json` still carries a stale `enable_editor_tools` config key (harmless, ignored).

---

## 13. Media & paths

- Media folders from settings `folders` (audio/image), overridden by the working agent's `context.folders`. Defaults: audio `res://tmp/Music`, image `res://tmp/Pictures`.
- `_resolve_media_uri`: `res://` passthrough; `/` → `res://`; else resolve against the kind's folder (audio exts: mp3/wav/ogg/sample/flac/m3u/m3u8; else image).
- Splash folder: `<images>/splash` or `res://splash`.

---

## 14. Supplement — decisions missed in the first pass

**Agent loop interaction**
- The agent can **pause for user input** (`agent_paused_for_user`): shows the question, sets the composer placeholder, waits. A continue-style reply (`_looks_like_continue`: continuar-free continue markers (continue/go ahead/yes/ok)…) resumes with a step-budget extension (`agent_step_extension`, default +12).
- **Max-steps limit** pauses with a question ("reached the N-step limit — reply «continue»…") rather than hard-stopping.
- Stall detection: repeated-response signature, degenerate-repetition detection, failed-batch tracking (stop after 2 all-failed batches), empty-tool-tag streaks.

**Request queue & retry**
- Requests **queue while busy** (`queue_updated`/`request_dequeued`); status shows "busy · N queued" / "N queued".
- **Retry:** every send snapshots `_last_request_payload` (provider + prompt + options, minus conversation_messages); the error retry button re-dispatches it after removing the failed last message.
- **Request timeout** timer (`request_timeout` setting) shows "Request timed out".

**Bootstrap flow**
- On startup: chat has messages → about-only path; else → greeting. `_bootstrap_queue` + `_run_next_bootstrap` drive it; `_run_skill_call` issues the model query. Settle triggers retire the splash.

**Skills, models, capabilities**
- Skills dropdown (viewer header) + `/skill` command; active skill persisted to config; a skill change re-drops skill media, re-loads web links, re-bootstraps about.
- Skill frontmatter `model` (provider/model) drives the active model selection.
- **Model catalog** refreshes all providers; **capabilities** (vision/thinking) gate the vision toggle + image attach; unsupported vision disables image attach + paste and clears pending images.

**Context assembly**
- **Mention resolver** (`@`) resolves against project/skills/index and builds `attached_context` for the prompt.
- **Project index** auto-syncs; supplies retrieval context (non-minimal bootstrap mode) + index-status signals.
- `ContextVars.build/interpolate` substitutes `${context.*}` / skill vars in skill body + greetings.

**Chat rendering details**
- Body text is BBCode-formatted (`_format_body_bbcode`): step/section headings, rules, numbered/bulleted lists, ✅/❌ highlighting, markdown tables, inline bold/code/italic. Brackets escaped (`[lb]`/`[rb]`) to survive BBCode.
- **Thinking** is parsed out (`ThinkingTags`) and shown as a collapsible block (or routed to the log), never as raw text.
- Tool/code segments render as collapsible detail blocks (show/hide with line counts), copyable.

**Layout / chrome**
- **Responsive dock layout:** compact mode below 360px wide (hides shortcut hint, shrinks composer); autocomplete height capped relative to window.
- **Busy pole** (barber-pole) shows in the composer icon row while busy; replaced by the error strip on errors.
- Keyboard: Enter send, Shift+Enter newline, Ctrl+N new chat, Ctrl/Cmd+V paste image.

**Error scheme**
- Composer errors use `oops.*` locale keys (`_show_composer_error` maps a code → `oops.<code>`, falling back to `oops.error`).

**Theme variants**
- Config offers theme (light/dark) + palette selection; `_apply_theme` + `theme_manager` drive all colours. Message alignment (left/right), context depth (basic/intermediate/full), and line/paragraph spacing are user settings.

**Reconstruction stubs (known-incomplete in the rebuilt ai_interface.gd)**
- Not yet re-implemented / stubbed: context picker UI, history summary generation (no-ops), `_persist_context_field` / `_apply_context_document` (no-ops), `_update_harness_label` (removed), some viewer-tab styling. These need re-authoring + verification.

---

## 15. Non-obvious instructions, quirks & hidden features

**Working agreements (from the user, not visible in code)**
- External automation keeps **re-injecting debug hooks** (`_jo_ts`, stray JO_SHOT/JO_LOAD plumbing) into the code — the user cleans them up. Never leave such hooks behind; if found, they are not intentional.
- Never disturb the agent loop while refactoring (approved scope: safe removal only).
- Show working milestones (harness-verified) instead of going quiet; keep replies short and act instead of deliberating.
- Never run an unreviewed bulk script against source (rule adopted after the truncation incident).

**Environment quirks**
- The godot_wry **WebView addon** prints `Object 'WebView' already has member 'set_visible'` on every boot — pre-existing harmless noise, ignore it.
- WebKitGTK needs **X11** (`GDK_BACKEND=x11`); on Wayland sessions the window is XWayland. Harness forces this.
- **Zombie Godot instances cause GPU/X11 contention** → intermittent harness hangs (Iris Plus iGPU). Kill the actual `godot` PID — killing the bash wrapper leaves the child alive.
- Buffered stdout is **lost on timeout-kill** — a truncated log is not proof of where a run stalled.
- Harness screenshots are **2.5× scale** (`content_scale_factor = 2.5`) — account for it when measuring pixels.
- Provider endpoint `http://quadra.lan/v1` (model `ai/assistant`) responds ~130ms — local/fast.
- **The app writes back to `tmp/jo.json` at runtime** (working-agent history). Don't treat it as a static fixture; reads/writes can race.

**Hidden product behaviors (easy to miss)**
- The **send button doubles as STOP**: busy + empty composer → cancels the current request.
- **Alt + New-agent = replace** the active session; plain click = create new.
- **Two history stores**: session files (`res://tmp/history/chat_*.json`) AND the working agent's `tmp/jo.json` history — both must stay consistent.
- Session titles are **auto-derived from the first user message** (`_title_from_message`).
- **No model dropdown in the current UI** — model selection comes from the skill frontmatter `model` + config active selection (the old editor UI had one; it's intentionally gone).
- **Skill frontmatter contract**: `model`, `title`, `about`, `greetings`, `bookmarks`, `images`, `audio`, with `${context.*}` / `${context.skill.*}` interpolation in body + greetings.
- Splash image is **random per launch** from the splash folder (`randi`).
- History bulk-select uses an `_history_ignore_select_all` recursion guard; delete-confirm fires via `CONNECT_DEFERRED`.
- Sending while busy **queues** (`queue_updated`/`request_dequeued`); status strings distinguish queued vs busy+queued.
- `JO_LOAD=latest` picks the most recent history file; the harness auto-shows the about pane after loading.
- **Default-skill discrepancy to verify**: the plan said xmas is the default skill, but `tmp/jo.json` currently has `active_skill: "ai"` — confirm which is intended.
- Greeting bootstrap falls back to a **hard-coded English prompt** when the locale key is missing — one of the hard-codes the i18n pass must replace. **(RESOLVED 2026-12-22: `ui.greeting_prompt` added to en.json; fallback removed.)**

---

## 16. Session fixes — 2026-12-22 ("fix the UI and make the app work again")

**The greeting `String()` crash** — root cause chain, all fixed:
- `String(float)` / `String(Dictionary)` / `String(null)` have **no constructor** in Godot 4.8 — they abort the call stack and return garbage/empty. `context_depth` arrives as a float (16.0) from the SpinBox config; `_build_system_prompt_layers` wrapped it in `String()`. Fixed with type-safe conversion (int/float → `"intermediate"`, else `str()`).
- `_error_code_from_body` had the same landmine (`String(err.get("code", …))` with a null code → runtime abort → returned `""` → generic error strip). Now type-safe (`str()` on non-null variants, code→type fallback).

**Conversational mode (`agent_mode`)** — the agent loop unconditionally demanded tool calls; with editor tools gone, every short chat reply stalled into a Spanish nudge bubble. The handler now honours `options["agent_mode"]` (default true = old behaviour); `_pending_enable_tools` + a new `_agent_plain_mode` make plain requests finish on the first visible reply (`_compose_agent_output` returns `_agent_plain_text` in plain mode). The UI passes `agent_mode: false` for chat sends and bootstrap greeting/about. The agent loop itself is untouched (opt-in).

**Provider/model selection** — `config/default.json`'s provider id is `default` (not `quadra`; the stale `active_provider: quadra` in settings silently fell back). Stale `active_model: assistant` made the server 404 `model_not_found`. Fixed the data (`default` / `ai/assistant`) and `_apply_skill_model`: a `provider/model` spec only splits when the prefix is a **real provider id**, else the whole string is the model id (skills use `model: ai/assistant`).

**Skills path** — skills live in `config/skills/`, but the default was `res://skills` (nonexistent) → empty dropdown + empty about pane. Default fixed everywhere + a migration that replaces a stale saved `skills_path` whose directory doesn't exist.

**About pane** — three bugs: (1) `_stored_about` only read `context.about`; now falls back to `context.skill.about` (String only); (2) restored about never re-rendered after viewer setup → render + tab refresh at the end of `_load_working_agent`; (3) `MarkdownText`/`ActionsText` are `RichTextLabel`s with `scroll_active=false` and no `fit_content` → **0px height** inside their ScrollContainers (text existed but was invisible). Fixed with `fit_content = true` + a themed `default_color` override (default-theme dark text on the dark background was invisible anyway). About text now goes through `_format_body_bbcode` so `###`/`**`/bullets render properly.

**Failure messages are locale keys, never prose** — the handler emits `oops.*` keys (unknownProvider, providerDisabled, httpStart, emptyResponse, unusableResponse, thinkingOnly, invalidJson, responseError, stallNoAction, stallEmptyTools, stallToolFailures) and `ui.agent_step_*` keys for step summaries; the UI translates at the display boundary (`_show_composer_error`, `_on_agent_step_update`). Debug previews ("raw model response") stay out of the UI. All keys added to `en.json`; locale audit passes (232 keys checked). `ui.empty_state_hint` was missing (raw key shown to the user) — added.

**Spanish removal completed** — every Spanish string in the handler (nudges, stall messages, status summaries, pause/resume labels, bootstrap labels, `_detect_language`, `_language_hint_suffix`, es branches in locale_manager/config_dialog) is gone; English-only. Model-facing prompts stay English (they are prompts, not UI text).

**Tools pane debug gate restored** — `JO_DEBUG=true` gates `_tool_log_text` accumulation (`_is_debug_tools()`); without it the pane stays empty and its tab hides.

**Bootstrap determinism** — `_has_conversation_messages()` (on-screen children) was polluted by status panels/hints and intermittently sent an empty chat down the about-only path (no greeting, silently). Replaced with `_active_messages_count()` (restored history = source of truth). Added an invariant: when the bootstrap queue drains and the chat is still empty, the greeting is re-queued **once** (`_greeting_retry_done`). `_run_skill_call` with an empty provider now sets the status line instead of silently skipping.

**Working-agent context wins** — `_load_working_agent` now populates `_context_doc` and, when `context.active_skill` differs from the loaded skill, reloads skills + dropdown (context `ai` beats config `xmas`).

**Config data repairs** — `config/default.json`: `active_provider=default`, `active_model=ai/assistant`. `tmp/jo.json`: `skills_path=res://config/skills` (runtime state file; safe to fix).

**Verified via harness** (`JO_SHOT`/`JO_DUMP`): greeting bubble in English, splash settles, about pane renders formatted content, Gallery masonry shows skill images, Tools tab hidden without JO_DEBUG, zero script errors across runs.

**Bubble layout & composer strip (2026-12-22, later):**
- Assistant bubble: `⋮` menu hard-left, `ⓘ` info icon underneath it (popup: time/date, latency, in/out tokens, tokens/s — `~` prefix when estimated), text to the right wrapping. Labels-on puts the assistant label hard-left / user label hard-right (text → label).
- Metadata: handler `query_meta` signal (ms, in/out tokens, tokens/s, estimated) captured from API usage + request timing; stored per finished message.
- User bubble: dark neutral bg (#040404, dark surface scheme; palette-configurable via the `bubble_user` theme key) by default; assistant transparent. Toggles: `bubble_user_bg` (default true), `bubble_assistant_bg` (default false = "try both" later). Alignment default **left** for both (`message_alignment`).
- In-progress strip moved OUT of the chat bubble into the composer action bar (same slot as errors): stripped to one status line + thinking dots; icons (idle) / strip (busy) / error (failure) are mutually exclusive via `_update_action_bar_state`.
- Gallery view modes: top-right dropdown (Manual / Auto-scroll / Fade), persisted as `gallery_mode` setting; auto-scroll loops, fade crossfades page-by-page. Manual keeps touch-drag + keyboard + wheel scrolling; thumbnails support touch-tap (lightbox) and touch-drag (scroll). Lightbox closes on blank tap, image tap, mouse click, an on-screen ✕, and ESC; ESC also closes the artefact viewer.
- Gallery layout: masonry (variable-height tiles packed into the shortest column) with cells sized to the image aspect so nothing letterboxes; tiles EXPAND_FILL horizontally so they fill the width. (A one-per-row HFlowContainer attempt was rejected — user prefers the bigger masonry.) Scrolls vertically when tall.
- Jukebox restored: audio-folder fallback (`_scan_audio_folder`) when the skill lists no audio; `_parse_playlist` handles single audio files (was reading mp3 binary as a playlist).

**Top-level layout (2026-12-22, final):**
- The top bar is ONE full-width piece with a dotted underline (reparented at runtime via `_promote_top_bar` — must `remove_child` from the old parent before `add_child`, else Godot errors). Underneath: two resizable panes (chat + artefacts) in the HSplit.
- Artefact pane closes via its ✕; when closed the top bar shows a 👁 to reveal it (`_update_artefacts_button`).
- One status strip only: `_discard_pending_assistant()` frees a leftover bubble + status strip so requests never stack strips or leave empty bubbles (the about bootstrap routes to the markdown pane, discarding the pending chat bubble).
- Viewer tabs: Gallery (skill images), Recent (chat-received media), Jukebox (skill audio), Bookmarks (skill frontmatter links), Tools (operations), about. Chat media registers into Recent (`_register_recent_media`), skill media into Gallery/Jukebox/Bookmarks.

**Scene recovery + config rebuild (2026-12-22):**
- The user deleted `scenes/` (moved to trash). Git only held the legacy `plugin_ui` scene (references the dead `ui_plugin.gd`), so the real `ai_interface.tscn` was recovered from `/media/me/developer/.Trash-1000/files/scenes/` — it carries the ethereal borders (`ConversationBorder`/`ComposerBorder`), header spacers, and all four node scripts (`dotted_line`, `barber_pole`, `stardust_avatar`, `ethereal_border`). A from-scratch rebuild from `@onready` paths was the fallback and proved the tree contract, but the trashed file is authoritative.
- `addons/godot_wry` removed (legacy WebView): `_web_open` now just `OS.shell_open`; the X11-forcing startup blocks deleted from `main_script.gd`/`ui_harness.gd`; the stale `.godot/extension_list.cfg` entry cleared.
- Config now follows the `.jo` scheme: bundled defaults `res://defaults/default.json` (never hard-coded), user config discovered as `CWD/.jo/default.json` → `~/.jo/default.json`, user values deep-merged over defaults; required settings (active_model/active_provider/skills_path/folders/active provider endpoint+model) fail fast (push_error + quit) if undefined; saves go to the discovered user file or create `CWD/.jo/default.json`. Folder references (`settings.folders`: image/audio/history, plus skills_path) resolve relative refs against the `.jo` home (`resolve_folder`), so `./Pictures` → `.jo/Pictures`. `res://config/*` references all → `res://defaults/*` with a stale-path migration.
- `.jo/` on disk is the runtime home: `Pictures/<skill>/`, `Music/`, `skills/`, `history/<agent>/` (history files currently nested under `.jo/history/jo/`; new sessions save at the top level of the history dir).

---

## 17. Session work — 2026-12-22 (browser, gallery scoping, launch animation, performance)

**In-app web browser (`scripts/web_browser.gd`)** — new self-contained module, no web engine (godot_wry stays removed):
- Fetches a page via `HTTPRequest`, renders a **simplified HTML→bbcode** view in the links pane's `WebHost` slot (headings, paragraphs, lists, links, image placeholders; script/style/nav stripped; entities decoded). No JS/CSS — complex sites render partially.
- Domain **allow/block** lists from config: `web_in_app` (bool, default true), `web_allow` / `web_block` (domain-substring arrays). Blocked/not-allowed/`web_in_app=false` → `_web_open` falls back to `OS.shell_open`. Keys added to `defaults/default.json` + `.jo/default.json` for discoverability.
- Nav bar: back / forward / reload / address LineEdit / Go / close; history stack with forward-trim.
- `_web_open` reveals the **links** tab when it opens in-app (`_select_tab("links")`).
- Harness gained `JO_URL=<url>` to exercise the browser for screenshots.
- Verified: HTML→bbcode converter + allow/block logic via a headless `SceneTree` probe (block list rejects, allow list restricts, `web_in_app=false` disables); browser UI renders (nav + bookmarks + address bar) in a harness shot.

**Bookmarks fallback** — `_setup_web_links` now uses `_collect_bookmarks()`: skill frontmatter `bookmarks` first, else the config's curated top-level `web_links` (5 kids' sites). Note: `web_links` is a **top-level** config key, read via `config_manager.config.get("web_links", [])` — NOT `get_setting` (which only reads `settings.*`).

**Gallery scoping + performance** — the gallery was loading the entire Pictures tree (100+ full-res images → hundreds of synchronous GPU texture uploads → startup stall). Fixes:
- **Skill-scoped fallback:** `_scan_image_folder` now scans only the **active skill's own folder** (`<image>/<skill_id>`), never the whole tree. Skills that declare `images:` in frontmatter use that curated list; the folder scan is the fallback for skills with an empty list (e.g. xmas → `.jo/Pictures/xmas/`).
- **Downscaled thumbnails:** `_load_gallery_thumb` decodes + resizes to `THUMB_MAX_W` (360px, Lanczos) with a `_thumb_cache`; the lightbox loads full-res via `_load_res` on click. Columns get a 120px minimum width so the masonry is readable before the first resize.
- **Batched build:** `_refresh_gallery` places tiles `GALLERY_BATCH` (6) per frame via `_gallery_build_batched` / `_gallery_schedule_batch` (cancelled on rebuild) so a large folder never uploads everything in one frame.
- `_load_res` handles **absolute OS paths** (`.jo` media folders) directly via `Image.load_from_file` — `ResourceLoader` only understands `res://`/`user://`.
- Verified: xmas gallery shows only its ~11 Christmas images; harness run ~8s (was stalling).

**Launch** — the app opens **maximised / full-screen from the first frame** (no grow animation):
- Window setup is owned by the UI: `ai_interface._apply_launch_window` sets the title, `Window.MODE_MAXIMIZED`, full `content_scale_factor`, and `move_to_center()` (WM-safe). `main_script.gd` deliberately does no window setup — it delegates here — and plays the intro gradient fade.
- `_animate_to_fullscreen` (idempotent via `_fullscreen_done`) re-asserts maximised + full scale as a window-manager backstop (a very early mode set can be ignored by the WM), triggered 0.6s after `_ready` with `_settle_intro` as a further backstop.
- (Replaced an earlier "open compact 480×360 + tween `content_scale_factor` 1.0→2.5, then maximise" sequence — the mid-launch resize read as messy.)

**About-at-startup + clickable links** — `_bootstrap_chat` queues `{"kind":"about"}` when the skill frontmatter has an `about` flag (greeting runs first). Markdown links `[text](url)` convert to `[url]` bbcode in `_apply_inline_markdown`; `meta_clicked` on `markdown_text` + body labels routes to `_web_open`. (Signal is `meta_clicked`, not `meta_click`.)

**Config** — `web_in_app`/`web_allow`/`web_block` added to both default.json files. All work uncommitted on the working tree.

**Lazy gallery + about-first + on-disk thumbnails + about interpolation (2026-12-22, later):**
- **Gallery is lazy:** `_scan_image_folder` runs only when the Gallery tab is selected (`_select_tab("gallery")`), not at startup. `_apply_skill_media` no longer eager-scans. The Gallery tab still *shows* when the skill has images (frontmatter list or a `<image>/<skill_id>` folder) via `_has_tab_data` → `_skill_image_folder_exists`, so it's clickable before loading.
- **About is the first tab:** `_active_tab` defaults to `"markdown"`; `_refresh_viewer_tabs` prefers markdown while `not _tab_chosen_by_user` and about content exists (so a merely-available gallery folder can't steal the default). `_select_tab` sets `_tab_chosen_by_user = true`.
- **On-disk thumbnails:** `_load_gallery_thumb` → `_load_thumb_image` decodes the original once, resizes to `THUMB_MAX_W` (360, Lanczos), and saves a `.webp` (quality 0.85) to `<image>/.thumbs/<rel>.webp`; later loads read the small file (warm start ~1s faster). Memory cache `_thumb_cache` on top. Lightbox still loads full-res via `_load_res`. (Godot 4.8 method is `Image.save_webp`, not `save_to_webp`.)
- **About prompt interpolation bug:** the about bootstrap sent the **raw** skill body (`prompt = _active_skill_body()`) as the user prompt, so the model saw literal `${context.name}` / `${context.operator.name}` and refused ("I don't have the values…"). Fixed: `_run_skill_call` now runs `ContextVars.interpolate(_active_skill_body(), ContextVars.build(...))` for the about path. The greeting prompt (`ui.greeting_prompt`) is static English, no interpolation needed. Verified: about pane now generates the personalized Christmas story.

---

## 18. Compliance audit vs §R (2026-12-22)

Audit of the working tree against the contract in §R. Status: ✅ compliant · ⚠️ partial ·
❌ pending. Bugs fixed during this audit are noted inline.

| Rule | Area | Status | Notes |
|------|------|--------|-------|
| R1 | Core product protected | ✅ | Chat / composer / artefact panes are the focus; nothing debug-related in chat. |
| R2 | i18n / English-only | ✅ | All `_tr()` keys exist in `en.json` (331 keys, grep-vs-json audit clean). Hardcoded tooltips/placeholders in `ai_interface.gd` (jukebox) + `config_dialog.gd` moved to `en.json`. Spanish removed (§16). **Residual:** `web_browser.gd` still has hardcoded nav strings — moot once it's replaced by WebView (R10). |
| R3 | No debug hooks in prod | ✅ | Only `JO_DEBUG` (sanctioned Tools-pane gate, §16) in `scripts/`. `JO_SHOT`/`JO_LOAD`/etc. live only in `test/ui_harness.gd`. |
| R4 | Chat / message window | ✅ | Tool/thinking → Tools pane; errors → composer strip; bubble actions ⓘ/⋮ present. |
| R5 | Composer | ✅ | Send-as-avatar (spin/heartbeat/stop); error strip. |
| R6 | Artefact panes | ⚠️ | About-first ✅, gallery lazy/skill-scoped/on-disk thumbs ✅, lightbox mouse ✅. **Pending:** R6.4 jukebox cover-art overlay redesign, R6.7 skills dropdown → top row, bookmarks hover bg. |
| R7 | Top bar / history | ✅ | Name badge + title + history; refresh-models & vision icons removed (this audit also removed the orphaned `refresh_models_button` refs that broke the parse). History cards sized per R7.2. |
| R8 | Global hover / selection | ⚠️ | **Done:** icons 50%→hover (`_apply_hover_fade`) on header icons (new-agent/history/artefacts/delete) + composer attach icons + bubble actions (R8.1); shared selection-style foundation in `bubble_styles.gd` (`selection_bg`/`selection_styles`/`apply_row_selection`, theme-aware via the `selection` palette key); bookmark rows wired (R8.2/R6.5). **Next:** wire selection bg into history/playlist rows; unify button hover everywhere. |
| R9 | Themes / palettes | ⚠️ | `config.theme`/`config.palette` keys + `_apply_theme`/`theme_manager` exist. **Verify** instant redraw on palette select. |
| R10 | Real browser | ❌ | godot_wry WebView GDExtension now **loads** (`ClassDB WebView = true`; `page_load_started/finished`, `ipc_message` signals; `load_url`/`load_html`/`eval`). **Not wired** — `web_browser.gd` (fake bbcode) still in use. Overlay caveat (R10.2) governs layout. **Next.** |
| R11 | Config `.jo` scheme | ✅ | defaults→`.jo`→`~/.jo` override, `resolve_folder`, fail-fast (§16). |
| R12 | Skills / greetings / about | ✅ | Greeting from `prompt.messages`+skill `greetings`; about keeps old pane + loading pulse (§17). |
| R13 | Launch | ✅ | Small/centred → animate to fullscreen (§17). |
| R14 | Code quality | ✅ | No `doc`/context classes recreated; `preload` consts; naming per §9. |
| R15 | Working agreements | ✅ | Recorded in §15; bulk-script rule enforced. |

**Bugs fixed this audit:**
- `_load_thumb_image` crashed with `Image height must be greater than 0` — `Image.resize()` has no
  `-1` aspect shorthand; now computes the scaled height explicitly and skips 0-sized decodes.
- `_apply_context_summary` logged `Parse JSON failed … got 'I'` when the model replied with prose —
  now only attempts `JSON.parse_string` when the text begins with `{`, else line-split fallback.
- Removed orphaned `refresh_models_button` `@onready` + references (button was deleted from the
  scene) that broke parsing; `_on_refresh_models_pressed` removed (catalog refresh still fires from
  startup/skill-change call sites).

---

## 19. Tool-calling mechanism — design agreement (2026-12-22) **[PENDING — superseded in detail by `TOOLING.md`]**

> The canonical design contract for this subsystem is **`TOOLING.md`** (capability model,
> fault taxonomy, module architecture, phased plan). This section records only the original
> agreement snapshot; where they differ, TOOLING.md wins within the subsystem, SPEC.md wins
> on product laws.

Markdown-document-driven capability system. Every capability (skill or tool) is a
frontmatter + body document parsed by `skills_manager.gd`'s mini-parser; tools are the
same contract plus two fields. Decisions confirmed with the operator below.

### 19.1 Document contract
- **Shared:** `id`, `title`, `description`, `inputSchema`. **Tool-only extras:** `outputSchema`
  and `handler`.
- `inputSchema` is the question/control list (`key`, `control: text|number|long_text|choice|toggle`, `title`, `description`, `required`,
  `minLength`/`maxLength`, `minimum`/`maximum`, `options`, `default`) — it drives both the
  onboarding wizard and the tooling-mode form renderer. One control language, everywhere.
- `outputSchema` describes what the handler returns; results are validated and rendered
  against it.
- `handler` addresses a function as a colon-free relative reference, e.g.
  `tool_handlers/<name>_run.gd#on_call`, resolved against the tools root and loaded via
  GDScript `load()` (no `res://` — parser law forbids colons in scalars). No central
  registry; each tool carries its own handler pointer.
- **Validation fails fast (L8/R11):** any missing required field, malformed schema, or
  unresolvable handler reference → named fault surfaced loudly (error strip / Tools pane).
  A tool never loads half-valid and never fails quietly.

### 19.2 Modes
- `--admin` launch flag → **operator mode**: the model may choose skills *and* tools.
- Default → **user mode**: skills only; tools are invisible to the catalog and prompts.
- Onboarding stays governed by `audience: operator` + `--hello` as today.

### 19.3 Skills-as-automatic-tools
- Every request serializes all loaded skills as tool definitions automatically —
  formalising the former `get_skills_catalog_prompt` catalog into the tool-call surface.
- New **"skills" icon in the action bar** above the composer toggles the offering:
  unticked → skills are withheld from the model's tool choices only. An active skill
  remains selectable via the dropdown and `/skill` (withholding ≠ disabling). The
  ticked state persists like other settings.

### 19.4 Routing a chosen call
- **Names a skill** → it becomes the active skill; standard behaviour takes over (R12:
  greeting re-triggers, about regenerates behind the loading pulse, skill media drops,
  links reload, skill `model` applies). The canvas does NOT enter tooling mode.
- **Names a tool** (admin mode only) → the artefact canvas enters **tooling mode**:
  - Form components built from `inputSchema`, populated with the proposed call data.
  - **Approve gates execution** (human-in-the-loop): nothing runs before approval.
  - Approve → args validated → handler executed → result checked against `outputSchema`
    (mismatch = loud named fault) → result fed back to the model → canvas exits tooling mode.
- Tool noise never reaches chat (R4.1/L3): tooling lives in the canvas + Tools pane (`JO_DEBUG`).

### 19.5 Self-referential affordances (active skill)
- Once a skill is active, its own frontmatter contributes tool choices — assembled only
  from what exists: `bookmarks` → browse (Links viewer focused, page opened), `audio` →
  play (Jukebox focused, track plays), `images` → lightbox (image flies to centre view).
- Choosing one of these skips tooling mode entirely: the appropriate viewer is brought
  into focus and its default action fired directly. Available in both modes (derived from
  skills, not tools).
- Principle: the system can only reach for capabilities it actually owns — self-describing
  and self-driving within the bounds of its own tools and skills.

### Implementation sketch (phased)
1. Tools registry/discovery module: bundled `defaults/tools/` → `.jo/tools` override (L10),
   parse, fail-fast schema validation, handler `load()` resolution. Extend/reuse
   `skills_manager.gd` parsing rather than duplicating the mini-YAML.
2. Request assembly: serialize skill catalog (+ active-skill media tools) into the model's
   tool surface, honouring the skills toggle and the admin gate; wire into
   `ai_model_handler` prompt/tool layers without disturbing the agent loop (R15.1).
3. Action bar: skills icon toggle (i18n keys, persisted setting, hover language R8).
4. Artefact viewer **tooling mode**: inputSchema-driven form (reusing the control set),
   Approve button, outputSchema-driven result render.
5. Migrate `hello.md` onto the full tool contract (`outputSchema` + `handler`); retire
   hard-coded wizard glue where it can be done cleanly.
6. i18n keys + grep-vs-json audit; harness-verified screenshots (test/ui_harness.tscn only).

## 20. Session work — 2026-12-24 (kid UX batch: friendly error modal, centred introductions chat, on-screen keyboard)

Three pieces smoothing first-contact and everyday chat for a small child. Suite 20/20 green; two new probe gates. All flow-agnostic where noted (introductions flow and normal chat behave the same).

**Friendly error UX (`scripts/error_modal.gd`, new)** — a model/network query failure now raises a modal instead of the error strip:
- "JO hit a bump" + a warm, non-technical line; buttons **Try again** / **Keep using JO** (`error.modal_title` / `error.network_message` / `error.try_again` / `error.keep_using`).
- While the failure stands, the composer shows its error state (`_set_composer_error_state`): red border, prompt disabled, send button swapped for a ⚠ glyph carrying the same text (tooltip). Success, dismiss, or retry clears it.
- **Try again** (or the ⚠) re-sends through the existing retry path (`_retry_request(_last_request_payload)`); **Keep using JO** dismisses and leaves chat usable.
- The error **strip** is not retired: voice/transcription errors still surface there (`_show_voice_error`). Only the generic `_show_composer_error` lost its production caller (query failures route to the modal); e2e still exercises the strip, so retiring it is a clean-up candidate, not this batch.

**Introductions chat sizing (`ai_interface.gd`)** — hiding the artefact viewer for introductions let the split stretch the chat to the full window. `ChatVBox` is now wrapped in a runtime `MarginContainer` (`_setup_intro_chat_layout` / `_teardown_intro_chat_layout`, the `_promote_top_bar` reparent pattern):
- Wide windows (≥ `INTRO_CHAT_NARROW_W` = 820): the chat is a centred column at `INTRO_CHAT_FRACTION` (0.5) of the width. Narrow: full width (no margins).
- Re-centres on every resize/rotation (`wrap.resized` → `_update_intro_chat_layout`); teardown hands `ChatVBox` back to `MainSplit` at its original index.
- Gate: `test/intro_chat_probe.tscn` (14 checks) — centring maths, wrapper structure, restoration.

**On-screen keyboard (`scripts/on_screen_keyboard.gd`, new + wiring)** — Settings → General → **Keyboard: Device / On-screen** (setting `keyboard`, default `device`; saved via the dialog's `Keyboard` row):
- `device`: unchanged — the tablet's own keyboard on prompt focus.
- `onscreen`: the prompt goes `FOCUS_NONE` so the device soft-keyboard can never rise; a tap on the prompt raises JO's own keyboard (`_on_prompt_gui_input` → `_toggle_onscreen_keyboard`). Tap the prompt again to lower it; **send dismisses** it.
- The keyboard docks as the last child of `RootVBox` (below the panes). Containers skip `visible == false` children, so the hidden keyboard reserves no space and the chat keeps the full window.
- Kid QWERTY: four rows — `qwertyuiop / asdfghjkl / ⇧ zxcvbnm ⌫ / space` — big touch targets, momentary shift (upper-cases the next letter, then releases). Keys route into the prompt (`_on_kb_key_typed` appends, `_on_kb_backspace` deletes); floating trays follow the composer automatically (`_position_composer_trays` reads its global rect).
- Re-applied at startup + on config save (`_apply_keyboard_setting` via `_on_configuration_saved`).
- Gate: `test/keyboard_probe.tscn` (12 checks) — modes, suppression, tap-to-show, docking (full height, inside the window), key routing, hide, restore.

**Layout gotchas confirmed (don't re-learn the hard way):**
- An `HSplitContainer` can't centre a single visible child — hide the viewer and the other side stretches full width. Centre with a `MarginContainer` wrapper (equal side margins), not by fighting the split.
- Runtime reparenting is safe `_promote_top_bar`-style (`remove_child` before `add_child`, restore the original index); `@onready` refs + signal connections survive the move, but path-literal `get_node` lookups under the moved subtree return null meanwhile (all null-guarded here).
