# JO — TODO

The working checklist. `[x]` done, `[ ]` pending. Governed by `SPEC.md` (the contract) and
`UI_AI.md` (the decision log). Nothing is "nice to have" — everything here must land
functional, elegant, tasteful and beautiful.

> **Boundary:** the **onboarding** surface (`scripts/onboarding.gd`, `scripts/onboarding_wizard.gd`
> and their `ui.onboarding.*` keys) is owned by another team. Leave it alone — don't edit their
> files or add their keys. Their keys are currently missing from `en.json` (their WIP); that's
> theirs to finish. Everything below is non-onboarding.

## Themes / palettes (R9)

- [x] Palette set in settings (`theme` + `palette`), `theme_manager` as source of truth.
- [x] Instant redraw on palette select — `_apply_theme()` now runs on config save (was stale).

## Real browser (R10)

- [x] godot_wry WebView GDExtension installed + loads (`ClassDB WebView = true`).
- [ ] Replace the fake `web_browser.gd` bbcode renderer with a real `WebView` node (overlay layout per R10.2).

---

## Voice interaction (new)

- [x] Pure voice core: `voice_vad.gd`, `voice_fsm.gd`, `voice_wake.gd` (clock/IO-free, testable).
- [x] OpenAI transcription door: `voice_stt.gd` (multipart WAV → `/audio/transcriptions`, `{"text"}`, named faults).
- [x] Device leg: `voice_capture.gd` (mic open, RMS meter, mono-PCM16 WAV; graceful degradation).
- [x] Spectrum analyser: `voice_spectrum.gd` (palette-tinted bars, idle shimmer).
- [x] Rider: `voice_session.gd` (VAD→FSM→STT, wake-gated talk, barge-in, epoch discipline).
- [x] 🎙 speech icon (one-shot) + 🗣 talk toggle (right-aligned) in the action bar.
- [x] Action bar becomes the spectrum analyser while listening.
- [x] Voice mode: composer + send step aside; avatar flies to top-middle of chat, grows to 300%, animates for listening + speaking.
- [x] Barge-in (talk over an in-flight answer → cancel + capture afresh).
- [x] ESC cancels voice mode.
- [x] Settings → Voice tab: mic device + mic test (level meter), wake word, VAD thresholds, barge-in, speak-replies, STT model/endpoint/key, permission note.
- [x] i18n keys for all voice strings (`ui.voice_*`, `oops.voice_*`, `config.voice_*`).
- [ ] Verify the mic actually captures on this machine (AudioEffectCapture bus routing) — hardware-dependent.
- [ ] Verify end-to-end once the transcription backend is up (currently "not quite working").
- [ ] Speak-replies: wire a real speech door (TTS) when one lands; until then speak is structural.
- [ ] Acoustic wake (KWS) instead of transcribe-and-check, if precision demands it.

## Global hover / selection system (R8)

- [x] Icon hover fade (50%→full) on header icons + composer attach icons + bubble actions + voice icons.
- [x] Shared selection-style foundation (`bubble_styles.gd`: `selection_bg` / `selection_styles` / `apply_row_selection`).
- [x] Bookmark rows + jukebox playlist rows + history cards wired to the selection hover.
- [ ] Unify button hover everywhere (one treatment, palette-driven).

## Artefact panes (R6)

- [x] About-first tab, gallery lazy/skill-scoped/on-disk thumbs, lightbox mouse support.
- [ ] Jukebox cover-art overlay redesign (title top / album bottom, 1.25em rows, play-on-hover, all-playlists tab).
- [x] Skills dropdown → top bar (slim, truncated label + full-name tooltip).

## modelViewer skill (3D models) — DONE (GLB-first, after the real WebView browser R10)

- [x] Display 3D models as a skill's artefacts — GLB-first via `GLTFDocument` (`append_from_file` + `generate_scene`); the engine has no FBX importer, so the `.fbx` examples were removed (user-approved) and only GLB folders show.
- [x] Thumbnails in the artefact canvas — a "Models" tab of gallery-style tiles (folder preview image + title); click → the 3D stage.
- [x] The stage is a 3D lightbox (`scripts/model_stage.gd`): orbit with mouse/finger drag, wheel/pinch zoom, recentre / zoom− / zoom＋ buttons, ✕ or ESC to close; auto-spins until touched; re-centres when the window / content-scale resizes.
- [x] Skill frontmatter contract: a `models:` list (wired into `trains.md`) like images/audio, with a `.jo/Models` folder-scan fallback for skills that list none.

## Top bar / history (R7)

- [x] Name badge + title + history; refresh-models & vision icons removed.
- [x] History card sizing + meta/stats layout; history popup large + centred.

## Config / `.jo` (R11) · Skills/greetings/about (R12) · Launch (R13)

- [x] `.jo` discovery + override + fail-fast; greetings from config+skill; about loading pulse; small→fullscreen launch.

## Code quality (R14) / process (R15)

- [x] No debug hooks in production; no recreated doc/context classes; preload-const wiring.
- [x] `ai_model_handler.gd` decomposed (2026-12-22): thin coordinator + `scripts/model/` (client, eval, messages, text, prompts, agent_loop, sampler). Frozen surface intact; probe battery green incl. live-flow smoke. Details: UI_AI §1.
- [ ] Continue god-class decomposition (`ai_interface.gd` → domain modules).
- [ ] i18n audit sweep for any remaining hardcoded strings beyond the fixed set.

## Bugs fixed (this cycle)

- [x] Gallery thumbnail resize crash (`Image.resize` has no `-1` aspect shorthand).
- [x] Summary JSON parse error on prose replies.
- [x] Orphaned `refresh_models_button` refs (parse break).

## Tool-calling mechanism (design: `TOOLING.md` — authoritative plan & checklist; UI_AI §19 is the snapshot)

- [x] Tools registry/discovery module: `defaults/tools/` → `.jo/tools` override (L10), fail-fast validation, co-located-first handler resolution via `load()` — **landed** (TOOLING.md phases 1–2, probes green).
- [ ] Request assembly: catalogue assembly + both serializers + prompt-section plumbing **landed dormant** (3a); withheld-when-unticked wired to the setting, but the toggle UI itself is pending (below).
- [x] `--admin` operator mode: runtime flag, session-scoped, never persisted — **landed** (3a).
- [ ] Action bar "skills" icon toggle (i18n keys, persisted setting, R8 hover language) — setting exists; icon is views-team territory (4b).
- [ ] Artefact canvas **tooling mode**: form + approve-gated panel state machine **landed standalone** (4a, 47-check probe); mounting in the artefact host pending (4b). Routing machinery (`plan_response`, envelopes, bounded continuation) **landed pure** (3m, 89-check probe); live wiring pending (3b).
- [ ] Self-referential active-skill tools: derivation + route plans + ack builders landed; dispatch/mount pending (phase 5).
- [ ] Skill-named call → standard active-skill behaviour (R12): classification landed; R12 activation wiring pending (3b).
- [ ] Migrate `hello.md` onto the full tool contract — additive fields landed early (phase 2); wizard convergence deferred, risk-managed (phase 6).
- [ ] i18n keys + grep-vs-json audit; harness-verified screenshots — 14 `ui.tooling.*` keys in; audit/screenshots pending (phase 7).