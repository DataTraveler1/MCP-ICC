Use live PowerShell Universal MCP if those tools are available in this chat.

First check for PSU built-in MCP tools named `list_resource_types` and `list_resources`. Namespace prefixes are OK. Generic MCP resource listing does not count.

If the PSU tools are missing, answer:

```text
PSU MCP tools are not visible to this chat. Use scripts/Invoke-McpIccLiveBrief.ps1 for direct live MCP proof.
```

If the PSU tools are present, call:

1. `list_resource_types`
2. `list_resources` with type `PowerShellUniversal.Dashboard` and filter `*mcp-icc*`
3. `list_resources` with type `PowerShellUniversal.Script` and filter `mcp-icc-*`
4. `list_resources` with type `PowerShellUniversal.Variable` and filter `mcp-icc-state`

Confirm that live PSU contains:

- `/apps/mcp-icc`
- `mcp-icc-get-health.ps1`
- `mcp-icc-get-runbook.ps1`
- `mcp-icc-acknowledge-incident.ps1`
- `mcp-icc-reset-demo.ps1`
- `mcp-icc-state`

Get the current triage brief from live PSU. Prefer a live tool path that can run or inspect `mcp-icc-get-health.ps1`. If this chat only has PSU built-in discovery tools and cannot invoke the health script, use the discovered dashboard, script, and variable resources to rank the three demo signals. Do not change anything or acknowledge the incident.

Answer only this:

```text
Three active signals:
First action:
Why first:
Next safe PSU action:
```
