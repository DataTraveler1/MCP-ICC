# Codex MCP Setup For PSU

MCP is the tool connection layer between Codex and PowerShell Universal.

Think of it as a plug socket, not as magic inside the prompt:

- PowerShell Universal exposes tools at `/api/v1/mcp`.
- Codex only sees those tools after its MCP config has been loaded.
- A prompt can ask Codex to use PSU MCP tools, but it cannot make missing tools appear in an already-started chat.

## One-Time Setup

The simplest local setup is a token file:

```text
MCP-ICC/token.txt
```

The file should contain only the PSU app token. Do not commit it.

From the package folder, run:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\Start-McpIccCodexSession.ps1 -ServerUrl http://your-psu-server:5000 -LaunchCode
```

There is no built-in default server URL. Use the URL of your disposable PSU test instance.

That script:

- reads `token.txt`
- loads the value into `PSU_MCP_ICC_APP_TOKEN` for the current process
- configures Codex MCP with `codex mcp add`
- launches VS Code on the package folder when `-LaunchCode` is supplied
- does not print the token

You can also set an app token in an environment variable from a local terminal:

```powershell
$env:PSU_MCP_ICC_APP_TOKEN = '<paste-token-here>'
```

That process-scoped command is enough for a same-terminal CLI test. For the VS Code extension, prefer `Start-McpIccCodexSession.ps1 -LaunchCode`, or use a user environment variable and restart or reload VS Code so the extension process can see it.

For a persistent Windows user variable:

```powershell
[Environment]::SetEnvironmentVariable('PSU_MCP_ICC_APP_TOKEN', '<paste-token-here>', 'User')
```

Then register the PSU MCP endpoint with Codex:

```powershell
codex mcp add psu-local1 --url http://your-psu-server:5000/api/v1/mcp --bearer-token-env-var PSU_MCP_ICC_APP_TOKEN
```

Restart the Codex chat or reload VS Code. This is the step that makes the tools appear in a fresh chat.

Check the result:

```powershell
codex mcp list
```

Healthy:

```text
psu-local1  http://your-psu-server:5000/api/v1/mcp  PSU_MCP_ICC_APP_TOKEN  enabled  Bearer token
```

Unhealthy:

```text
No MCP servers configured yet.
```

If unhealthy, do not rewrite the prompt. Configure Codex MCP first, reload the Codex chat or VS Code, and check again.

## Direct MCP Proof

If the current Codex chat cannot see PSU MCP tools, you can still verify the live PSU MCP endpoint directly:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\Invoke-McpIccLiveBrief.ps1 -ServerUrl http://your-psu-server:5000
```

That helper calls `/api/v1/mcp`, verifies ICC resources, invokes the live health script through PSU, and prints the commander brief.

## Security Notes

- Do not paste tokens into chat.
- Do not put tokens in public docs.
- Do not show raw `Authorization` headers.
- Prefer bearer-token environment variables over static config values.
- Use a disposable test instance for this demo.
- Do not use this package against production.
