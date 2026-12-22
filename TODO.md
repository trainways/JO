# JO TODO

_Composer / chrome cleanup — requested after Windows testing (v0.1.13)._

## Chrome & composer
- [ ] Remove the footer status bar entirely. The version keeps floating in the
      corner — transparent background, no layout impact.
- [ ] Route every status / hint / error message into the composer's placeholder
      text (the bottom-left messages die; the placeholder is the message area).
- [ ] Move the composer action icons inside the text area, right-hand side.
      They disappear once typing starts — compact, and the textarea is reused
      to show the action bar. The busy pole takes up space INSIDE the text
      input area too.
- [ ] The composer height must stay consistent — never grow needlessly. Anything
      that appears/disappears (autocomplete, attachments, busy pole, status)
      must overlay or reserve space, never push the layout.
- [ ] '@' mentions and '/' commands must use the SAME mechanism: a floating
      popup that overlays. Neither may shift the layout (nothing but a user
      resize moves the panes).
- [ ] Add a floating "jump to bottom" button — bottom-right, overlay, visible
      only when the conversation is scrolled up. Not part of the layout.

## Features
- [ ] '@' mentions: artifacts only for now — anything that is an image, audio
      file, model, or bookmark. Strip the other mention types they used to
      support; those features get rebuilt from ground up later.
- [ ] Skills interpolation: EVERY access of a skill (especially prompts) must
      go through the canonical SkillsManager interpolation, so a raw `${...}`
      can never reach a message bubble or the backend. Audit + fix.
- [ ] Artefact tabs with nothing to display stay hidden (verify / re-fix).