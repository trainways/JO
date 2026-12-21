---
kind: tool
id: shape_oop
title: Shape Out Of Place
description: The input schema is a stray word instead of a list or an explicit empty marker
handler: tool_handlers/shape_run.gd#on_call
inputSchema: weather
outputSchema: []
---

A bare scalar where a list belongs — named, not guessed past.