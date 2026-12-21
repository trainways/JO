---
kind: tool
id: hello
audience: operator
handler: tool_handlers/hello_run.gd#on_call
title: Hello
description: First-run onboarding — meets the operator, names the AI, primes the runtime
greetings:
    - role: user
      content:
        text: "Just after the welcoming setup, greet ${context.operator.name} warmly by name. Introduce yourself as ${context.name} and offer to explore something wonderful together. Keep it short and joyful."
inputSchema:
    - key: operator.name
      control: text
      title: What should your companion call you?
      description: Your name — your companion remembers it and greets you by it
      required: true
      minLength: 2
      maxLength: 40
    - key: name
      control: text
      title: What should your companion be called?
      description: The AI's own name — keep JO, or choose any name you like
      required: true
      default: JO
      minLength: 2
      maxLength: 24
outputSchema:
    - key: status
      format: text
      title: Status
    - key: defaults_path
      format: text
      title: Config written to
    - key: agent_path
      format: text
      title: Working agent updated
---

# Hello — the operator onboarding tool

This document follows the same markdown pattern as a skill (frontmatter between
`---` fences, then a body), but it is a **tool**, not a user-facing skill: it is
loaded by the onboarding wizard for the admin/operator and never appears in the
skills UI. It lives under `res://defaults/tools/` (bundled, read-only, never
copied into the `.jo` home).

## When it runs

- First launch, when no `.jo` home exists yet (`CWD/.jo`, then `~/.jo` — the
  discovery order in `app_paths.gd`).
- Any launch started with `--hello`, optionally carrying a new AI name —
  `--hello Nova` pre-fills the AI-name question (the schema field keyed
  `name`) with *Nova*; the wizard still runs and the answer stays editable.

Once onboarding has completed, the `.jo` home exists, so the wizard never runs
again unless `--hello` is used.

## The --{tool-name} door

Every markdown file under `defaults/tools/` is an admin operation invocable
from the command line as `--<basename>` — `--hello` runs this tool, and a
future `defaults/tools/doctor.md` would run as `--doctor`. An optional hint
token (`--hello Nova` or `--hello=Nova`) pre-fills the field keyed `name`,
when the tool defines one.

Requests are collected at launch and run as sequential modals BEFORE the
standard experience; cancelling one skips the rest of the queue. Tokens
matching no tool file are ignored silently — the engine shares the `--`
namespace, so a mistyped operation can't be distinguished from an engine
flag. The registry IS the directory: drop a well-formed tool document in
and its `--name` door works on the next build.

## The input schema

`inputSchema` is a list of questions — one per wizard step. Each entry:

| field | meaning |
| --- | --- |
| `key` | dotted path merged into the agent context — `operator.name` nests under `context.operator`, a bare `name` is top level |
| `control` | one of `text` (short text), `number` (short number), `long_text`, `choice` (enum, needs `options`), `toggle` (boolean) |
| `title` / `description` | presented above the control, one step at a time |
| `required` | blocks advancing while the answer is empty |
| `minLength` / `maxLength` | character bounds for the text controls |
| `minimum` / `maximum` | bounds for the number control |
| `options` | the selectable values for a choice control |
| `default` | pre-fill value — an existing context value wins, and `--hello <name>` wins for the AI-name field |

Warnings are helpful and specific: a missing required answer, a length bound,
a number range, or an absent choice each name the rule that was broken.

## What completion does

1. The bundled defaults (`res://defaults/default.json`) are re-read fresh —
   they may have changed, so everything stays config-driven.
2. The answers are merged into the context at their dotted keys, and the
   merged document is saved to `<.jo home>/default.json`, priming the runtime.
3. The same answers are deep-merged into the working agent's context
   (`<.jo home>/jo.json`), preserving whatever history and fields already live
   there — so `${context.operator.name}` and `${context.name}` resolve for the
   very first conversation.
4. This document's `greetings` frontmatter becomes the greeting base
   (`prompt.messages`), so the standard greeting pattern welcomes the operator
   by name — sourced here, never hardcoded in scripts.

## Parser law

Frontmatter scalars must not contain a colon (the mini-YAML parser in
`skills_manager.gd` splits on the first `:`), and indentation is space-based.
Keep titles and descriptions punctuation-simple.