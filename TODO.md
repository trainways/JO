# JO TODO

_Composer / chrome cleanup — requested after Windows testing (v0.1.13)._

## Chrome & composer
- [x] Remove the footer status bar entirely. The version keeps floating in the
      corner — transparent background, no layout impact.
- [x] Route every status / hint / error message into the composer's placeholder
      text (the bottom-left messages die; the placeholder is the message area).
- [x] Move the composer action icons inside the text area, right-hand side.
      They disappear once typing starts — compact, and the textarea is reused
      to show the action bar. The busy pole takes up space INSIDE the text
      input area too (thin glow bar along its bottom edge; it is now the only
      busy cue — the old "Thinking…" strip is gone).
- [x] The composer height must stay consistent — never grow needlessly. Anything
      that appears/disappears (autocomplete, attachments, busy pole, status)
      must overlay or reserve space, never push the layout. The attachment tray
      + error strip now float above the composer (scene-root overlays stacked
      over the autocomplete), so showing them never grows the composer (e2e).
- [x] '@' mentions and '/' commands use the SAME mechanism: a floating popup
      (reparented to the scene root, z-index above the panes) that overlays the
      composer. Verified it never shifts the composer/message layout (e2e check).
- [x] Add a floating "jump to bottom" button — bottom-right, overlay, visible
      only when the conversation is scrolled up. Not part of the layout (it
      floats on the scene root, so it can never reflow the panes).

## Features
- [x] **History consolidation**: `.jo/history/jo/` is now the single canonical
      store — one file per conversation `{title, description, history:{messages},
      id, pinned, archived, updated_at}`. `chat_history.gd` persists/loads there;
      the LLM summary writes title/description onto each conversation; the 17
      legacy `user://` sessions were migrated (verified, then source removed).
      - [x] follow-up: retire the now-dead legacy helpers (`_load_history_file`,
        `_latest_history_file`, `_messages_from_history_file`) and reconsider
        `_persist_working_agent_history` (still writes a history copy into
        `jo.json`, which should stay context-only).
- [ ] '@' mentions: artifacts only (images, audio, models, bookmarks), attached
      by IRI reference + carried to the model as an MCP resource. Strips
      scene/selection/skill/file/folder (rebuilt from ground up later). Scoped in
      **MCP.md** — phase 1 is the artefacts-only picker + `.jo/mcp` manifest + IRI
      reference blocks; the MCP server + MCP-aware send path follow.
- [x] Skills interpolation: audited every skill path. Active-skill content, the
      catalog, about/greetings and the summary context all interpolate; the one
      gap was the @skill mention (raw body → attached_context → system prompt).
      model_prompts now interpolates attached_context (unknown ${...} left
      untouched) + a probe check. Raw `${...}` can't reach a bubble/backend.
- [x] Artefact tabs with nothing to display stay hidden — `_refresh_viewer_tabs`
      hides every tab whose `_has_tab_data` is false (About/markdown stays);
      covered by the skill-conditional-tabs e2e (a skill that declares no models
      hides the Models tab).