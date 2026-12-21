---
kind: tool
id: schema_sinner
title: Schema Sinner
description: Three entries break three different schema rules
handler: tool_handlers/sinner_run.gd#on_call
inputSchema:
    - key: mood
      control: sparkle
      title: How do you feel?
    - key: colour
      control: choice
      title: Pick a colour
    - key: count
      control: number
      title: How many?
      minLength: 1
outputSchema:
    - key: echo
      format: text
      title: Echo
---

Expect invalid_schema faults for the unknown control, the option-less choice,
and the length bound placed on a number control.