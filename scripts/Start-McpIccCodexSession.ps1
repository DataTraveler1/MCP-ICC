# Loads token.txt into the Codex MCP bearer-token environment variable,
# configures the PSU MCP server, and optionally launches VS Code.
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$ServerUrl,

    [string]$TokenPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'token.txt'),

    [string]$WorkspacePath = (Split-Path $PSScriptRoot -Parent),

    [string]$McpServerName = 'psu-local1',

    [string]$TokenEnvVar = 'PSU_MCP_ICC_APP_TOKEN',

    [switch]$PersistUserEnvironment,

    [switch]$LaunchCode,

    [string]$CodeCommand = 'code'
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $TokenPath)) {
    throw "Token file not found: $TokenPath"
}

$token = (Get-Content -LiteralPath $TokenPath -Raw).Trim()
if ([string]::IsNullOrWhiteSpace($token)) {
    throw "Token file is empty: $TokenPath"
}

[Environment]::SetEnvironmentVariable($TokenEnvVar, $token, 'Process')
if ($PersistUserEnvironment) {
    [Environment]::SetEnvironmentVariable($TokenEnvVar, $token, 'User')
}

if (-not ($ServerUrl -match '^https?://')) {
    $ServerUrl = "http://$ServerUrl"
}

$mcpUrl = $ServerUrl.TrimEnd('/') + '/api/v1/mcp'
$codexCommand = Get-Command -Name codex -ErrorAction Stop

$existingList = (& $codexCommand.Source mcp list) -join "`n"
if ($existingList -match "(?m)^$([regex]::Escape($McpServerName))\s") {
    & $codexCommand.Source mcp remove $McpServerName | Out-Null
}

& $codexCommand.Source mcp add $McpServerName --url $mcpUrl --bearer-token-env-var $TokenEnvVar | Out-Null

[pscustomobject]@{
    McpServerName            = $McpServerName
    McpUrl                   = $mcpUrl
    TokenPath                = $TokenPath
    TokenEnvVar              = $TokenEnvVar
    TokenLoadedForProcess    = $true
    TokenPersistedForUser    = [bool]$PersistUserEnvironment
    TokenValuePrinted        = $false
    CodexMcpList             = (& $codexCommand.Source mcp list) -join "`n"
    NextStep                 = if ($LaunchCode) { 'Launching VS Code. Paste prompts/01-live-triage.md after the Codex chat starts.' } else { 'For VS Code extension use, close VS Code and rerun with -LaunchCode, or use -PersistUserEnvironment and reload VS Code.' }
} | ConvertTo-Json -Depth 4

if ($LaunchCode) {
    $workspaceRoot = (Resolve-Path -LiteralPath $WorkspacePath).Path
    Start-Process -FilePath $CodeCommand -ArgumentList @('-n', $workspaceRoot) -WorkingDirectory $workspaceRoot -WindowStyle Normal
}
