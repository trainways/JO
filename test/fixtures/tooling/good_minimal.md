---
kind: tool
id: ping
title: Ping
description: Answers with a friendly pong so the calling loop can be exercised end to end
handler: tool_handlers/ping_run.gd#on_call
inputSchema: []
outputSchema: []
---

A parameterless tool. The handler reference names a file that the loader phase
resolves — document validation checks the reference's syntax only.