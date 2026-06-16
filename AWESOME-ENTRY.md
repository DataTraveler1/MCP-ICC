# Awesome PSU Entry Draft

## MCP Incident Command Center

A compact community demo add-on for PowerShell Universal `2026.2.x` showing how Codex can use PSU's MCP endpoint to discover live resources, inspect scripts and variables, reason over an incident dashboard, and recommend the next safe operator action.

The package installs a fake incident-command dashboard, four safe `mcp-icc-*` scripts, and a PSU variable-backed state model. The operational action is intentionally non-destructive: acknowledging the incident updates demo state through a PSU job so the dashboard shows the audit trail.

Highlights:

- Uses PSU built-in MCP discovery: `list_resource_types` and `list_resources`
- Demonstrates server-side command awareness with `command_help`
- Shows dashboard reload through `reload_resource`
- Keeps customer-facing incident state fake and safe
- Includes Codex setup notes, a direct live MCP proof helper, and hands-on prompts for dev testing
- Designed for disposable PSU dev/test instances, not production

Start here:

```text
MCP-ICC/README.md
```

Primary demo URL after install:

```text
/apps/mcp-icc
```
