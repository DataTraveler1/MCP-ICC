# Calls the live PowerShell Universal MCP endpoint directly, verifies the ICC
# demo resources, then prints the commander brief. This avoids depending on
# whether a particular Codex chat has dynamically injected PSU MCP tools.
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$ServerUrl,

    [string]$AppTokenEnvVar = 'PSU_MCP_ICC_APP_TOKEN',

    [string]$TokenPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'token.txt'),

    [string]$AppToken,

    [switch]$Json
)

$ErrorActionPreference = 'Stop'

function Get-McpIccAppToken {
    if (-not [string]::IsNullOrWhiteSpace($AppToken)) {
        return $AppToken
    }

    $token = [Environment]::GetEnvironmentVariable($AppTokenEnvVar, 'Process')
    if ([string]::IsNullOrWhiteSpace($token)) {
        $token = [Environment]::GetEnvironmentVariable($AppTokenEnvVar, 'User')
    }
    if ([string]::IsNullOrWhiteSpace($token)) {
        $token = [Environment]::GetEnvironmentVariable($AppTokenEnvVar, 'Machine')
    }
    if ([string]::IsNullOrWhiteSpace($token) -and (Test-Path -LiteralPath $TokenPath)) {
        $token = (Get-Content -LiteralPath $TokenPath -Raw).Trim()
    }

    if ([string]::IsNullOrWhiteSpace($token)) {
        throw "No app token was provided. Set '$AppTokenEnvVar', create token.txt beside the package, or pass -AppToken."
    }

    return $token
}

function ConvertFrom-McpIccMcpContent {
    param([string]$Content)

    $data = @(($Content -split "`r?`n") | Where-Object { $_ -like 'data:*' } | ForEach-Object { $_.Substring(5).TrimStart() })
    if ($data.Count -eq 0) {
        $data = @($Content)
    }

    return (($data -join "`n") | ConvertFrom-Json)
}

function Invoke-McpIccMcpRequest {
    param(
        [Parameter(Mandatory)][hashtable]$Body,
        [string]$SessionId
    )

    $headers = @{
        Authorization = 'Bearer ' + $script:Token
        Accept        = 'application/json, text/event-stream'
    }

    if ($SessionId) {
        $headers['Mcp-Session-Id'] = $SessionId
    }

    $response = Invoke-WebRequest -Uri "$script:Server/api/v1/mcp" -Method Post -Headers $headers -ContentType 'application/json' -Body ($Body | ConvertTo-Json -Depth 20 -Compress) -TimeoutSec 25

    return [pscustomobject]@{
        Response = $response
        Parsed   = ConvertFrom-McpIccMcpContent -Content $response.Content
    }
}

function Invoke-McpIccMcpTool {
    param(
        [Parameter(Mandatory)][string]$Name,
        [hashtable]$Arguments = @{},
        [Parameter(Mandatory)][string]$SessionId,
        [Parameter(Mandatory)][int]$Id
    )

    Invoke-McpIccMcpRequest -SessionId $SessionId -Body @{
        jsonrpc = '2.0'
        id      = $Id
        method  = 'tools/call'
        params  = @{
            name      = $Name
            arguments = $Arguments
        }
    }
}

function Get-McpIccMcpText {
    param($Parsed)

    if (-not $Parsed -or -not $Parsed.result -or -not $Parsed.result.content) {
        return ''
    }

    return (($Parsed.result.content | Where-Object type -eq 'text' | ForEach-Object text) -join "`n")
}

function ConvertFrom-McpIccJsonText {
    param([AllowNull()]$Value)

    $text = (($Value | Out-String).Trim())
    if ([string]::IsNullOrWhiteSpace($text)) {
        return $null
    }

    return ($text | ConvertFrom-Json)
}

function Assert-McpIccTextContains {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Text,
        [Parameter(Mandatory)][string[]]$Expected
    )

    foreach ($item in $Expected) {
        if ($Text -notmatch [regex]::Escape($item)) {
            throw "$Name did not include expected item: $item"
        }
    }
}

if (-not ($ServerUrl -match '^https?://')) {
    $ServerUrl = "http://$ServerUrl"
}

$script:Server = $ServerUrl.TrimEnd('/')
$script:Token = Get-McpIccAppToken

$initialize = Invoke-McpIccMcpRequest -Body @{
    jsonrpc = '2.0'
    id      = 1
    method  = 'initialize'
    params  = @{
        protocolVersion = '2025-03-26'
        capabilities    = @{}
        clientInfo      = @{
            name    = 'mcp-icc-live-brief'
            version = '1.0'
        }
    }
}

$sessionId = @($initialize.Response.Headers['Mcp-Session-Id'])[0]
if ([string]::IsNullOrWhiteSpace($sessionId)) {
    throw 'MCP initialize did not return Mcp-Session-Id.'
}

[void](Invoke-McpIccMcpRequest -SessionId $sessionId -Body @{ jsonrpc = '2.0'; method = 'notifications/initialized'; params = @{} })

$toolsList = Invoke-McpIccMcpRequest -SessionId $sessionId -Body @{ jsonrpc = '2.0'; id = 2; method = 'tools/list' }
$resourceTypes = Invoke-McpIccMcpTool -SessionId $sessionId -Id 3 -Name list_resource_types
$dashboards = Invoke-McpIccMcpTool -SessionId $sessionId -Id 4 -Name list_resources -Arguments @{ type = 'PowerShellUniversal.Dashboard'; filter = '*mcp-icc*' }
$scripts = Invoke-McpIccMcpTool -SessionId $sessionId -Id 5 -Name list_resources -Arguments @{ type = 'PowerShellUniversal.Script'; filter = 'mcp-icc-*' }
$variables = Invoke-McpIccMcpTool -SessionId $sessionId -Id 6 -Name list_resources -Arguments @{ type = 'PowerShellUniversal.Variable'; filter = 'mcp-icc-state' }

$builtInTools = @($toolsList.Parsed.result.tools.name | Sort-Object)
$resourceTypeText = Get-McpIccMcpText -Parsed $resourceTypes.Parsed
$dashboardText = Get-McpIccMcpText -Parsed $dashboards.Parsed
$scriptText = Get-McpIccMcpText -Parsed $scripts.Parsed
$variableText = Get-McpIccMcpText -Parsed $variables.Parsed

Assert-McpIccTextContains -Name 'resource types' -Text $resourceTypeText -Expected @(
    'PowerShellUniversal.Dashboard'
    'PowerShellUniversal.Script'
    'PowerShellUniversal.Variable'
)
Assert-McpIccTextContains -Name 'dashboards' -Text $dashboardText -Expected @('/apps/mcp-icc')
Assert-McpIccTextContains -Name 'scripts' -Text $scriptText -Expected @(
    'mcp-icc-get-health.ps1'
    'mcp-icc-get-runbook.ps1'
    'mcp-icc-acknowledge-incident.ps1'
    'mcp-icc-reset-demo.ps1'
)
Assert-McpIccTextContains -Name 'variables' -Text $variableText -Expected @('mcp-icc-state')

if (-not (Get-Command -Name Connect-PSUServer -ErrorAction SilentlyContinue)) {
    Import-Module Universal -ErrorAction Stop
}

try {
    Connect-PSUServer -ComputerName $script:Server -AppToken $script:Token | Out-Null
    $health = ConvertFrom-McpIccJsonText -Value (Invoke-PSUScript -Name 'mcp-icc-get-health.ps1' -Wait -WaitTimeout 25)
}
finally {
    $disconnectCommand = Get-Command -Name Disconnect-PSUServer -ErrorAction SilentlyContinue
    if ($disconnectCommand) {
        Disconnect-PSUServer -ErrorAction SilentlyContinue | Out-Null
    }
}

if (-not $health -or -not $health.Signals) {
    throw 'The health script did not return a signal brief.'
}

$signals = @($health.Signals | Sort-Object Priority)
$first = $health.FirstAction
if (-not $first) {
    $first = $signals | Select-Object -First 1
}

$summary = [pscustomobject]@{
    GeneratedAtUtc = (Get-Date).ToUniversalTime().ToString('o')
    ServerUrl      = $script:Server
    McpUrl         = "$script:Server/api/v1/mcp"
    BuiltInTools   = $builtInTools
    Resources      = [pscustomobject]@{
        Dashboard = '/apps/mcp-icc'
        Scripts   = @('mcp-icc-get-health.ps1', 'mcp-icc-get-runbook.ps1', 'mcp-icc-acknowledge-incident.ps1', 'mcp-icc-reset-demo.ps1')
        Variable  = 'mcp-icc-state'
    }
    SignalCount    = @($signals).Count
    Signals        = $signals.Title
    FirstAction    = $first.Title
    WhyFirst       = $first.WhyFirst
    NextSafeAction = 'Run mcp-icc-acknowledge-incident.ps1 as a PSU job.'
}

if ($Json) {
    $summary | ConvertTo-Json -Depth 8
    return
}

@"
Live PSU MCP proof:
- Endpoint: $($summary.McpUrl)
- Built-ins: $($builtInTools -join ', ')
- Dashboard: $($summary.Resources.Dashboard)
- Scripts: $($summary.Resources.Scripts -join ', ')
- Variable: $($summary.Resources.Variable)

Three active signals:
$((@($signals) | ForEach-Object { "- $($_.Title)" }) -join "`n")

First action:
$($summary.FirstAction)

Why first:
$($summary.WhyFirst)

Next safe PSU action:
$($summary.NextSafeAction)
"@
