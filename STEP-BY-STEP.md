# MCP ICC Step By Step

Use this community demo add-on in a disposable PowerShell Universal `2026.2.x` dev instance.

Start from the package folder you downloaded or cloned from GitHub:

```text
MCP-ICC/
```

If you copied the package out as a standalone add-on, start from that `MCP-ICC` folder instead.

Replace `http://your-psu-server:5000` in each command with your disposable PSU test instance. The package scripts do not default to a lab URL.

## 1. Add A Token

Create `token.txt` beside this file and paste only the PSU app token into it.

```text
MCP-ICC/
  token.txt
  scripts/
  prompts/
```

Do not commit `token.txt`.

For validated PSU `2026.2.0`, built-in MCP discovery requires an app token with an `Administrator` or `Operator` role. Use a disposable dev/test instance.

An environment variable also works:

```powershell
$env:PSU_MCP_ICC_APP_TOKEN = '<paste-token-here>'
```

## 2. Install The Demo

From this package folder:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\Install-McpIccDemo.ps1 -ServerUrl http://your-psu-server:5000
```

The installer creates or replaces:

- app `/apps/mcp-icc`
- variable `mcp-icc-state`
- script `mcp-icc-get-health.ps1`
- script `mcp-icc-get-runbook.ps1`
- script `mcp-icc-acknowledge-incident.ps1`
- script `mcp-icc-reset-demo.ps1`

## 3. Open The App

Open:

```text
http://your-psu-server:5000/apps/mcp-icc
```

You should see:

- `MCP Incident Command Center`
- `Critical` status
- `Customer Portal VM: Memory pressure critical`
- `Live Signals`
- `PSU Actions`
- `Agent Context`

Screenshots are optional, but this is usually the best app screenshot.

## 4. Prove Live PSU MCP

Run:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\Invoke-McpIccLiveBrief.ps1 -ServerUrl http://your-psu-server:5000
```

Healthy output shows:

- MCP endpoint `/api/v1/mcp`
- built-ins such as `list_resource_types`, `list_resources`, `command_help`, and `reload_resource`
- dashboard `/apps/mcp-icc`
- all four `mcp-icc-*` scripts
- variable `mcp-icc-state`
- the three active signals
- the first safe action

This command is the easiest proof that the package is talking to live PSU MCP and not only reading local files.

It verifies built-in MCP discovery first, then runs the demo health script through PSU to print a sanitized triage brief.

## 5. Optional Codex Setup

If you want Codex to call the PSU MCP tools directly, configure the MCP server:

```powershell
codex mcp add psu-local1 --url http://your-psu-server:5000/api/v1/mcp --bearer-token-env-var PSU_MCP_ICC_APP_TOKEN
```

Then restart the Codex chat or reload VS Code and check:

```powershell
codex mcp list
```

If the chat does not show PSU MCP tools, use the live brief helper from step 4. The helper still proves the live PSU MCP surface.

## 6. Ask The Agent

Use:

```text
prompts/01-live-triage.md
```

Optional follow-ups:

```text
prompts/02-hands-on-followups.md
```

If your current Codex chat cannot see PSU MCP tools, skip the prompt and use the live brief helper from step 4.

## 7. Run The Safe Action

In the dashboard, click `Acknowledge Incident`.

The action runs `mcp-icc-acknowledge-incident.ps1` as a PSU script/job and updates fake state only.

Expected result:

- status: `Acknowledged`
- severity: `Warning`
- acknowledgement metadata populated
- audit trail updated

## 8. Reset

Click `Reset Demo` or run `mcp-icc-reset-demo.ps1` in PSU.

The dashboard should return to the opening critical state.

## Publish Or Share

For a standalone GitHub share, keep this folder as `MCP-ICC` and keep `STANDALONE-PACKAGE.md` with it. Do not include `token.txt`, app tokens, raw `Authorization` headers, local validation output, or production environment details.
