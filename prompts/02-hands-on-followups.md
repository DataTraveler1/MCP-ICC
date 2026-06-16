# Hands-On Follow-Up Prompts

Use these after the live triage step succeeds.

## Command Help

```text
Use live PowerShell Universal MCP only. Before editing, call list_app_commands and command_help for the app commands you need. Keep it brief. Tell me the exact parameters that matter. No edits yet.
```

Expected proof:

- `list_app_commands`
- `command_help`
- `New-UDButton -OnClick`
- `Invoke-UDRedirect -Url`

## Small App Change Or Confirmation

```text
Using the live PSU resource path, add or confirm a safe operator response panel for the MCP Incident Command Center app: incident summary, recommended runbook, and acknowledge action. Keep it fast and non-destructive.
```

Expected behavior:

- no risky action
- acknowledge action stays backed by `mcp-icc-acknowledge-incident.ps1`
- any custom action stays under 25 seconds

## Reload

```text
Reload the ICC app through PSU MCP so the change is active. Use the discovered dashboard resource type. Do not guess the type.
```

Expected proof:

- `reload_resource`
- resource type `PowerShellUniversal.Dashboard`

## Wrap

```text
Check the ICC dashboard state and summarize what PSU resources, jobs, or state changed.
```

Expected finish:

- dashboard shows either the opening triage state or acknowledged state
- summary mentions PSU resources, variables, scripts, and jobs rather than treating the work as local code only
