# MCP Incident Command Center

A community demo add-on for PowerShell Universal `2026.2.x`.

This package shows how a PowerShell Universal instance can become agent-readable infrastructure through MCP. It installs a small fake incident dashboard, four safe PSU scripts, and a variable-backed state model that an AI coding agent can inspect through PSU MCP.

This is not an official PowerShell Universal product and it is not a production incident-management system. Use it only in a disposable PSU dev/test instance.

## Why This Exists

The useful part of the demo is not that an AI model can read a local folder. The useful part is that an agent can ask the live PSU instance:

- what resource types exist
- which apps, scripts, and variables match `mcp-icc`
- what command help is available on the target server
- how to reload a dashboard resource after a change
- which safe PSU script/job should handle the next action

Short version:

```text
PowerShell Universal is now agent-readable infrastructure.
```

## What It Installs

The installer creates or replaces these demo resources:

- App: `MCP Incident Command Center` at `/apps/mcp-icc`
- Variable: `mcp-icc-state`
- Scripts:
  - `mcp-icc-get-health.ps1`
  - `mcp-icc-get-runbook.ps1`
  - `mcp-icc-acknowledge-incident.ps1`
  - `mcp-icc-reset-demo.ps1`

The incident state is fake. The acknowledge action only updates `mcp-icc-state` and runs as a normal PSU script/job.

## Get It From GitHub

Clone or download the GitHub repository, then work from the repository root:

```text
MCP-ICC/
```

This repository is designed to stand on its own. See `STANDALONE-PACKAGE.md` for the exact copy shape and publish-time checklist.

Expected standalone shape:

```text
MCP-ICC/
  README.md
  STEP-BY-STEP.md
  CODEX-MCP-SETUP.md
  CHANGELOG.md
  LICENSE
  STANDALONE-PACKAGE.md
  token.example.txt
  scripts/
  prompts/
  screenshots/
```

## Requirements

- PowerShell Universal `2026.2.x`; validated against `2026.2.0`
- A PSU app token with enough permission to create apps, scripts, and variables on a test instance
- For built-in MCP discovery on validated PSU `2026.2.0`, the token needs an `Administrator` or `Operator` role
- PowerShell 7
- The `Universal` PowerShell module available where you run the installer
- Codex CLI or Codex VS Code extension if you want the agent to call PSU MCP tools directly

Do not use this package against production.

## Install The Demo

Create `token.txt` beside this README and paste only the PSU app token into that file.

```text
MCP-ICC/
  token.txt
  scripts/
  prompts/
```

Do not commit `token.txt`. This package includes `.gitignore` so `token.txt` stays local.

If you prefer environment variables, this also works:

```powershell
$env:PSU_MCP_ICC_APP_TOKEN = '<paste-token-here>'
```

Run the installer:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\Install-McpIccDemo.ps1 -ServerUrl http://your-psu-server:5000
```

Open the app:

```text
http://your-psu-server:5000/apps/mcp-icc
```

## Prove Live PSU MCP

Run:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\Invoke-McpIccLiveBrief.ps1 -ServerUrl http://your-psu-server:5000
```

That helper reads the app token from `PSU_MCP_ICC_APP_TOKEN` or `token.txt`, calls `/api/v1/mcp`, verifies the dashboard/scripts/variable, runs the live health script, and prints the commander brief without printing the token.

The helper requires your `-ServerUrl` on purpose. The package should not default to someone else's lab endpoint.

## Optional Codex Setup

Codex setup is optional. The direct live proof helper above is enough to verify the PSU MCP surface.

If you want Codex to call PSU MCP tools directly, read:

```text
CODEX-MCP-SETUP.md
```

Quick manual setup:

```powershell
codex mcp add psu-local1 --url http://your-psu-server:5000/api/v1/mcp --bearer-token-env-var PSU_MCP_ICC_APP_TOKEN
```

Restart the Codex chat or reload VS Code after setup, then check:

```powershell
codex mcp list
```

If PSU MCP tools are not visible in the current chat, use the direct live proof helper instead:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\Invoke-McpIccLiveBrief.ps1 -ServerUrl http://your-psu-server:5000
```

## Agent Prompts

After Codex MCP is configured and the chat has been restarted, paste:

```text
prompts/01-live-triage.md
```

Optional follow-ups live here:

```text
prompts/02-hands-on-followups.md
```

## Screenshots

Screenshots are optional. If you include them in your GitHub repo, put them under:

```text
screenshots/
```

Good screenshots:

- PSU resources showing `/apps/mcp-icc` and the four `mcp-icc-*` scripts
- the `/apps/mcp-icc` dashboard showing `Live Signals`
- terminal output from `Invoke-McpIccLiveBrief.ps1`
- an agent answer that ranks the signals and recommends the safe PSU action

## Walkthrough

Use:

```text
STEP-BY-STEP.md
```

Release notes live in:

```text
CHANGELOG.md
```

This package is MIT licensed. See `LICENSE`.

## Safety Notes

- The incident data is simulated.
- The acknowledge action changes fake demo state only.
- Do not publish `token.txt`.
- Do not paste app tokens into chat.
- Do not show raw `Authorization` headers.
- Do not run this against production.
