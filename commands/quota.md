---
description: Open the live FreeLLMAPI quota dashboard, routing chain, and remaining capacity
allowed-tools: mcp__freellmapi__quota_screen, mcp__freellmapi__quota_outlook, mcp__freellmapi__routing_info, mcp__freellmapi__provider_health
---

Inspect and present the live FreeLLMAPI status right now:
1. Call `mcp__freellmapi__quota_screen` (when available) so Claude Desktop renders the interactive HTML quota dashboard widget.
2. Also summarize `mcp__freellmapi__quota_outlook` / `mcp__freellmapi__routing_info` concisely: active `auto` / `tier:mid` / `tier:normal` provider health, remaining quota windows, and any providers in cooldown.
