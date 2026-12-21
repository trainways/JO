---
kind: tool
id: weather_now
title: Today's weather
description: Fetches the current weather for a place so JO can tell Jace about it
audience: operator
handler: tool_handlers/weather_run.gd#on_call
inputSchema:
    - key: place
      control: text
      title: Which place?
      description: A city or town name
      required: true
      minLength: 2
      maxLength: 60
outputSchema:
    - key: summary
      format: text
      title: Summary
    - key: temperature_c
      format: number
      title: Degrees celsius
---

Human-facing notes about this tool live in the body. The model never sees the
body — it meets the title, description and schemas only.