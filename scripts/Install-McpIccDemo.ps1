# Installs the shareable MCP Incident Command Center demo into a disposable
# PowerShell Universal test instance. The app token is read from an environment
# variable by default so it does not need to be pasted into docs or chats.
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$ServerUrl,

    [string]$AppTokenEnvVar = 'PSU_MCP_ICC_APP_TOKEN',

    [string]$TokenPath = (Join-Path (Split-Path $PSScriptRoot -Parent) 'token.txt'),

    [string]$AppToken
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($AppToken)) {
    $AppToken = [Environment]::GetEnvironmentVariable($AppTokenEnvVar, 'Process')
    if ([string]::IsNullOrWhiteSpace($AppToken)) {
        $AppToken = [Environment]::GetEnvironmentVariable($AppTokenEnvVar, 'User')
    }
    if ([string]::IsNullOrWhiteSpace($AppToken)) {
        $AppToken = [Environment]::GetEnvironmentVariable($AppTokenEnvVar, 'Machine')
    }
    if ([string]::IsNullOrWhiteSpace($AppToken) -and (Test-Path -LiteralPath $TokenPath)) {
        $AppToken = (Get-Content -LiteralPath $TokenPath -Raw).Trim()
    }
}

if ([string]::IsNullOrWhiteSpace($AppToken)) {
    throw "No app token was provided. Set environment variable '$AppTokenEnvVar', create token.txt beside this package, or pass -AppToken. Do not publish token.txt."
}

if (-not ($ServerUrl -match '^https?://')) {
    $ServerUrl = "http://$ServerUrl"
}

$server = $ServerUrl.TrimEnd('/')
$token = $AppToken

if (-not (Get-Command -Name Connect-PSUServer -ErrorAction SilentlyContinue)) {
    Import-Module Universal -ErrorAction Stop
}

Connect-PSUServer -ComputerName $server -AppToken $token | Out-Null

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
        [hashtable]$Body,
        [string]$SessionId
    )

    $headers = @{
        Authorization = 'Bearer ' + $token
        Accept        = 'application/json, text/event-stream'
    }

    if ($SessionId) {
        $headers['Mcp-Session-Id'] = $SessionId
    }

    $response = Invoke-WebRequest -Uri ($server.TrimEnd('/') + '/api/v1/mcp') -Method Post -Headers $headers -ContentType 'application/json' -Body ($Body | ConvertTo-Json -Depth 20 -Compress) -TimeoutSec 25
    return [pscustomobject]@{
        Response = $response
        Parsed   = ConvertFrom-McpIccMcpContent -Content $response.Content
    }
}

function Invoke-McpIccResourceReload {
    param([string]$ResourceType)

    $initialize = Invoke-McpIccMcpRequest -Body @{
        jsonrpc = '2.0'
        id      = 1
        method  = 'initialize'
        params  = @{
            protocolVersion = '2025-03-26'
            capabilities    = @{}
            clientInfo      = @{
                name    = 'mcp-icc-community-install'
                version = '1.0'
            }
        }
    }

    $sessionId = @($initialize.Response.Headers['Mcp-Session-Id'])[0]
    [void](Invoke-McpIccMcpRequest -Body @{ jsonrpc = '2.0'; method = 'notifications/initialized'; params = @{} } -SessionId $sessionId)
    [void](Invoke-McpIccMcpRequest -Body @{
        jsonrpc = '2.0'
        id      = 2
        method  = 'tools/call'
        params  = @{
            name      = 'reload_resource'
            arguments = @{ resourceType = $ResourceType }
        }
    } -SessionId $sessionId)
}

function New-McpIccInitialStateJson {
    [ordered]@{
        IncidentId         = 'INC-MCP-2026-002'
        Status             = 'Critical'
        Severity           = 'Critical'
        Message            = 'Customer Portal VM: Memory pressure critical'
        AffectedService    = 'Customer Portal'
        RecommendedRunbook = 'Acknowledge, verify synthetic pressure, notify portal owner, monitor recovery.'
        AcknowledgedBy     = $null
        AcknowledgedAtUtc  = $null
        UpdatedAtUtc       = (Get-Date).ToUniversalTime().ToString('o')
        LastAction         = 'Demo reset'
    } | ConvertTo-Json -Depth 8 -Compress
}

$stateReader = @'
function ConvertFrom-McpIccVariableValue {
    param([AllowNull()]$Value)
    $text = [string]$Value
    if ($text.TrimStart().StartsWith('<Objs')) {
        try {
            $xml = [xml]$text
            if ($xml.Objs.S) {
                return [string]$xml.Objs.S
            }
        }
        catch {
        }
    }
    return $text
}
'@

$initialState = New-McpIccInitialStateJson
$existingVariable = Get-PSUVariable -ComputerName $server -AppToken $token | Where-Object Name -eq 'mcp-icc-state'
if ($existingVariable) {
    Set-PSUVariable -Variable $existingVariable -Value $initialState -ComputerName $server -AppToken $token | Out-Null
    $variableAction = 'updated'
}
else {
    New-PSUVariable -Name 'mcp-icc-state' -Value $initialState -Database -Description 'MCP ICC demo state JSON. Safe fake incident state for /apps/mcp-icc.' -ComputerName $server -AppToken $token | Out-Null
    $variableAction = 'created'
}

$scripts = @(
    @{
        Name = 'mcp-icc-get-health.ps1'
        Description = 'Returns the current MCP Incident Command Center fake health state as compact JSON.'
        ScriptBlock = [scriptblock]::Create($stateReader + @'
            $raw = (Get-PSUVariable -Name 'mcp-icc-state' -Integrated).Value
            $raw = ConvertFrom-McpIccVariableValue -Value $raw
            if ([string]::IsNullOrWhiteSpace([string]$raw)) {
                $raw = '{"IncidentId":"INC-MCP-2026-002","Status":"Unknown","Severity":"Warning","Message":"Demo state missing","AffectedService":"Customer Portal","RecommendedRunbook":"Reset the demo state.","AcknowledgedBy":null,"AcknowledgedAtUtc":null,"UpdatedAtUtc":"","LastAction":"State missing"}'
            }
            $state = [string]$raw | ConvertFrom-Json
            $signals = @(
                [ordered]@{
                    Priority = 1
                    Status = $state.Status
                    Severity = $state.Severity
                    Title = $state.Message
                    Evidence = "Affected service: $($state.AffectedService); synthetic pressure threshold crossed."
                    WhyFirst = 'Customer-facing impact and a safe audited response path make this the first thing to address.'
                    RecommendedAction = 'Acknowledge the incident and verify the synthetic pressure state.'
                    Resource = 'mcp-icc-acknowledge-incident.ps1'
                }
                [ordered]@{
                    Priority = 2
                    Status = 'Needs Review'
                    Severity = 'Warning'
                    Title = 'Nightly verifier script reported a failed check'
                    Evidence = 'Demo signal: the verification lane needs operator review, but it is not customer-facing.'
                    WhyFirst = 'Important, but lower priority because it does not currently block the affected service.'
                    RecommendedAction = 'Review the failed verifier after the customer portal alert is acknowledged.'
                    Resource = 'mcp-icc-get-runbook.ps1'
                }
                [ordered]@{
                    Priority = 3
                    Status = 'Watch'
                    Severity = 'Info'
                    Title = 'Portal queue depth is 123'
                    Evidence = 'Demo signal: queue depth is elevated but below the response threshold.'
                    WhyFirst = 'Track it, but do not lead with it while a critical customer-facing alert is active.'
                    RecommendedAction = 'Keep watching the queue while the incident response starts.'
                    Resource = 'mcp-icc-state'
                }
            )
            [pscustomobject]@{
                IncidentId         = $state.IncidentId
                Status             = $state.Status
                Severity           = $state.Severity
                Message            = $state.Message
                AffectedService    = $state.AffectedService
                RecommendedRunbook = $state.RecommendedRunbook
                AcknowledgedBy     = $state.AcknowledgedBy
                AcknowledgedAtUtc  = $state.AcknowledgedAtUtc
                UpdatedAtUtc       = $state.UpdatedAtUtc
                LastAction         = $state.LastAction
                SyntheticCheck     = 'MemoryFreeGB < 999 demo threshold'
                SafeDemoState      = $true
                SignalCount        = @($signals).Count
                FirstAction        = $signals | Select-Object -First 1
                Signals            = $signals
            } | ConvertTo-Json -Depth 8 -Compress
'@)
    }
    @{
        Name = 'mcp-icc-get-runbook.ps1'
        Description = 'Returns the safe operator runbook for the MCP Incident Command Center fake incident.'
        ScriptBlock = [scriptblock]::Create($stateReader + @'
            $raw = (Get-PSUVariable -Name 'mcp-icc-state' -Integrated).Value
            $raw = ConvertFrom-McpIccVariableValue -Value $raw
            $state = [string]$raw | ConvertFrom-Json
            [pscustomobject]@{
                IncidentId              = $state.IncidentId
                Title                   = 'Customer Portal synthetic memory pressure response'
                Summary                 = $state.RecommendedRunbook
                Steps                   = @(
                    'Acknowledge the alert in PowerShell Universal.'
                    'Verify the pressure is synthetic demo state, not a real host change.'
                    'Notify the portal owner that the demo incident is being handled.'
                    'Monitor the dashboard for acknowledged or reset state.'
                )
                DestructiveActions      = @()
                ExpectedDurationSeconds = 3
            } | ConvertTo-Json -Depth 8 -Compress
'@)
    }
    @{
        Name = 'mcp-icc-acknowledge-incident.ps1'
        Description = 'Acknowledges the MCP ICC fake incident by updating mcp-icc-state. Fast, safe, and non-destructive.'
        ScriptBlock = [scriptblock]::Create($stateReader + @'
            $raw = (Get-PSUVariable -Name 'mcp-icc-state' -Integrated).Value
            $raw = ConvertFrom-McpIccVariableValue -Value $raw
            $state = [string]$raw | ConvertFrom-Json
            $now = (Get-Date).ToUniversalTime().ToString('o')
            $state.Status = 'Acknowledged'
            $state.Severity = 'Warning'
            $state.AcknowledgedBy = if ($env:USERNAME) { $env:USERNAME } else { 'PSU Operator' }
            $state.AcknowledgedAtUtc = $now
            $state.UpdatedAtUtc = $now
            $state.LastAction = "Acknowledged by job at $now"
            $json = $state | ConvertTo-Json -Depth 8 -Compress
            $variable = Get-PSUVariable -Name 'mcp-icc-state' -Integrated
            Set-PSUVariable -Variable $variable -Value $json -Integrated | Out-Null
            [pscustomobject]@{
                IncidentId        = $state.IncidentId
                Status            = $state.Status
                Severity          = $state.Severity
                AcknowledgedBy    = $state.AcknowledgedBy
                AcknowledgedAtUtc = $state.AcknowledgedAtUtc
                LastAction        = $state.LastAction
                SafeAction        = $true
            } | ConvertTo-Json -Depth 8 -Compress
'@)
    }
    @{
        Name = 'mcp-icc-reset-demo.ps1'
        Description = 'Resets the MCP ICC demo to the opening critical state.'
        ScriptBlock = {
            $now = (Get-Date).ToUniversalTime().ToString('o')
            $state = [ordered]@{
                IncidentId         = 'INC-MCP-2026-002'
                Status             = 'Critical'
                Severity           = 'Critical'
                Message            = 'Customer Portal VM: Memory pressure critical'
                AffectedService    = 'Customer Portal'
                RecommendedRunbook = 'Acknowledge, verify synthetic pressure, notify portal owner, monitor recovery.'
                AcknowledgedBy     = $null
                AcknowledgedAtUtc  = $null
                UpdatedAtUtc       = $now
                LastAction         = "Demo reset by job at $now"
            }
            $json = $state | ConvertTo-Json -Depth 8 -Compress
            $variable = Get-PSUVariable -Name 'mcp-icc-state' -Integrated
            Set-PSUVariable -Variable $variable -Value $json -Integrated | Out-Null
            $state | ConvertTo-Json -Depth 8 -Compress
        }
    }
)

$scriptActions = foreach ($script in $scripts) {
    $existingScript = Get-PSUScript -ComputerName $server -AppToken $token | Where-Object Name -eq $script.Name
    if ($existingScript) {
        Remove-PSUScript -Id $existingScript.Id -ComputerName $server -AppToken $token | Out-Null
        New-PSUScript -Name $script.Name -ScriptBlock $script.ScriptBlock -Description $script.Description -Environment 'PowerShell 7' -ComputerName $server -AppToken $token | Out-Null
        [pscustomobject]@{ Name = $script.Name; Action = 'recreated' }
    }
    else {
        New-PSUScript -Name $script.Name -ScriptBlock $script.ScriptBlock -Description $script.Description -Environment 'PowerShell 7' -ComputerName $server -AppToken $token | Out-Null
        [pscustomobject]@{ Name = $script.Name; Action = 'created' }
    }
}

$appContent = @'
function Get-McpIccState {
    try {
        $raw = (Get-PSUVariable -Name 'mcp-icc-state' -Integrated).Value
        if ([string]$raw -and ([string]$raw).TrimStart().StartsWith('<Objs')) {
            try {
                $xml = [xml]([string]$raw)
                if ($xml.Objs.S) {
                    $raw = [string]$xml.Objs.S
                }
            }
            catch {
            }
        }
        if ([string]::IsNullOrWhiteSpace([string]$raw)) { throw 'mcp-icc-state is empty.' }
        return ([string]$raw | ConvertFrom-Json)
    }
    catch {
        return [pscustomobject]@{
            IncidentId         = 'INC-MCP-2026-002'
            Status             = 'Unknown'
            Severity           = 'Warning'
            Message            = 'Demo state could not be read.'
            AffectedService    = 'Customer Portal'
            RecommendedRunbook = 'Run mcp-icc-reset-demo.ps1 to restore demo state.'
            AcknowledgedBy     = $null
            AcknowledgedAtUtc  = $null
            UpdatedAtUtc       = (Get-Date).ToUniversalTime().ToString('o')
            LastAction         = $_.Exception.Message
        }
    }
}

function Get-McpIccStatusColor {
    param([string]$Severity)
    switch ($Severity) {
        'Critical' { '#b42318' }
        'Warning' { '#b7791f' }
        'Healthy' { '#107c41' }
        'Info' { '#2563eb' }
        default { '#4b5563' }
    }
}

function Get-McpIccSignals {
    param($State)

    @(
        [pscustomobject]@{
            Priority = 1
            Status = [string]$State.Status
            Severity = [string]$State.Severity
            Title = [string]$State.Message
            Evidence = "Affected service: $($State.AffectedService); synthetic pressure threshold crossed."
            WhyFirst = 'Customer-facing impact and a safe audited response path make this the first thing to address.'
            RecommendedAction = 'Acknowledge the incident and verify the synthetic pressure state.'
            Resource = 'mcp-icc-acknowledge-incident.ps1'
        }
        [pscustomobject]@{
            Priority = 2
            Status = 'Needs Review'
            Severity = 'Warning'
            Title = 'Nightly verifier script reported a failed check'
            Evidence = 'Demo signal: the verification lane needs operator review, but it is not customer-facing.'
            WhyFirst = 'Important, but lower priority because it does not currently block the affected service.'
            RecommendedAction = 'Review the failed verifier after the customer portal alert is acknowledged.'
            Resource = 'mcp-icc-get-runbook.ps1'
        }
        [pscustomobject]@{
            Priority = 3
            Status = 'Watch'
            Severity = 'Info'
            Title = 'Portal queue depth is 123'
            Evidence = 'Demo signal: queue depth is elevated but below the response threshold.'
            WhyFirst = 'Track it, but do not lead with it while a critical customer-facing alert is active.'
            RecommendedAction = 'Keep watching the queue while the incident response starts.'
            Resource = 'mcp-icc-state'
        }
    )
}

New-UDApp -Title 'MCP Incident Command Center' -Content {
    New-UDStyle -Style '
        body { background: #f7f8fa; }
        .mcp-icc-shell { max-width: 1180px; margin: 0 auto; padding: 24px; font-family: Segoe UI, sans-serif; color: #1f2937; }
        .mcp-icc-band { border-left: 8px solid var(--accent); background: #ffffff; padding: 18px 20px; box-shadow: 0 1px 8px rgba(31,41,55,.10); display: flex; justify-content: space-between; gap: 16px; align-items: flex-start; }
        .mcp-icc-title { font-size: 26px; font-weight: 700; margin: 0 0 4px; }
        .mcp-icc-subtitle { font-size: 14px; color: #4b5563; margin: 0; }
        .mcp-icc-pill { border: 1px solid var(--accent); color: var(--accent); border-radius: 999px; padding: 6px 12px; font-size: 13px; font-weight: 700; white-space: nowrap; }
        .mcp-icc-grid { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 12px; margin: 16px 0; }
        .mcp-icc-card { background: #ffffff; border: 1px solid #e5e7eb; border-radius: 6px; padding: 14px; min-height: 92px; }
        .mcp-icc-label { font-size: 12px; color: #6b7280; text-transform: uppercase; letter-spacing: .02em; }
        .mcp-icc-value { font-size: 18px; font-weight: 700; margin-top: 6px; overflow-wrap: anywhere; }
        .mcp-icc-panels { display: grid; grid-template-columns: 1.25fr .75fr; gap: 14px; align-items: start; }
        .mcp-icc-panel { background: #ffffff; border: 1px solid #e5e7eb; border-radius: 6px; padding: 16px; }
        .mcp-icc-panel h2 { font-size: 18px; margin: 0 0 10px; }
        .mcp-icc-panel h3 { font-size: 14px; margin: 14px 0 6px; color: #374151; }
        .mcp-icc-list { margin: 0; padding-left: 20px; }
        .mcp-icc-list li { margin-bottom: 6px; }
        .mcp-icc-brief { background: #ffffff; border: 1px solid #e5e7eb; border-radius: 6px; padding: 16px; margin-bottom: 14px; }
        .mcp-icc-brief h2 { font-size: 18px; margin: 0 0 8px; }
        .mcp-icc-decision { background: #fff7ed; border: 1px solid #fed7aa; border-radius: 6px; padding: 12px; margin: 10px 0 14px; }
        .mcp-icc-decision strong { color: #9a3412; }
        .mcp-icc-signal-grid { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 10px; }
        .mcp-icc-signal { border: 1px solid #e5e7eb; border-left: 6px solid var(--accent); border-radius: 6px; padding: 12px; min-height: 156px; background: #ffffff; }
        .mcp-icc-signal-top { display: flex; justify-content: space-between; gap: 8px; align-items: flex-start; margin-bottom: 8px; }
        .mcp-icc-rank { background: #111827; color: #ffffff; border-radius: 999px; padding: 2px 8px; font-size: 12px; font-weight: 700; white-space: nowrap; }
        .mcp-icc-signal-title { font-size: 15px; font-weight: 700; margin: 0 0 8px; }
        .mcp-icc-signal-text { font-size: 13px; color: #4b5563; margin: 0 0 6px; }
        .mcp-icc-signal-resource { font-size: 12px; color: #6b7280; overflow-wrap: anywhere; }
        .mcp-icc-action-row { display: flex; gap: 10px; flex-wrap: wrap; margin-top: 14px; }
        .mcp-icc-job-note { background: #f9fafb; border: 1px solid #e5e7eb; border-radius: 6px; margin-top: 14px; padding: 10px 12px; font-size: 13px; color: #374151; }
        .mcp-icc-strip { margin-top: 14px; display: flex; gap: 8px; flex-wrap: wrap; }
        .mcp-icc-chip { background: #eef2f7; border: 1px solid #d7dde8; border-radius: 999px; padding: 4px 10px; font-size: 12px; }
        @media (max-width: 960px) { .mcp-icc-signal-grid { grid-template-columns: 1fr; } }
        @media (max-width: 840px) { .mcp-icc-band { display: block; } .mcp-icc-pill { display: inline-block; margin-top: 10px; } .mcp-icc-grid, .mcp-icc-panels { grid-template-columns: 1fr; } .mcp-icc-shell { padding: 14px; } }
    ' -Content {
        New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-shell' } -Content {
            New-UDDynamic -Id 'mcp-icc-dashboard' -Content {
                $state = Get-McpIccState
                $statusColor = Get-McpIccStatusColor -Severity $state.Severity
                $ackText = if ($state.AcknowledgedAtUtc) { "$($state.AcknowledgedBy) at $($state.AcknowledgedAtUtc)" } else { 'Not acknowledged' }
                $signals = @(Get-McpIccSignals -State $state)
                New-UDElement -Tag 'section' -Attributes @{ className = 'mcp-icc-band'; style = @{ '--accent' = $statusColor } } -Content {
                    New-UDElement -Tag 'div' -Content {
                        New-UDElement -Tag 'p' -Attributes @{ className = 'mcp-icc-title' } -Content { 'MCP Incident Command Center' }
                        New-UDElement -Tag 'p' -Attributes @{ className = 'mcp-icc-subtitle' } -Content { 'PowerShell Universal 2026.2.x demo | /apps/mcp-icc | safe fake incident state' }
                    }
                    New-UDElement -Tag 'span' -Attributes @{ className = 'mcp-icc-pill'; style = @{ '--accent' = $statusColor } } -Content { [string]$state.Severity }
                }

                New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-grid' } -Content {
                    New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-card' } -Content {
                        New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-label' } -Content { 'Status' }
                        New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-value'; style = @{ color = $statusColor } } -Content { [string]$state.Status }
                    }
                    New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-card' } -Content {
                        New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-label' } -Content { 'Affected Service' }
                        New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-value' } -Content { [string]$state.AffectedService }
                    }
                    New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-card' } -Content {
                        New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-label' } -Content { 'Incident' }
                        New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-value' } -Content { [string]$state.IncidentId }
                    }
                    New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-card' } -Content {
                        New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-label' } -Content { 'Acknowledgement' }
                        New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-value' } -Content { $ackText }
                    }
                }

                New-UDElement -Tag 'section' -Attributes @{ className = 'mcp-icc-brief' } -Content {
                    New-UDElement -Tag 'h2' -Content { 'Live Signals' }
                    New-UDTypography -Text "There are $(@($signals).Count) active signals right now. This page shows the live PSU state; ask the agent to rank impact and choose the first safe action." -Variant 'body1'
                    New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-signal-grid' } -Content {
                        foreach ($signal in ($signals | Sort-Object Priority)) {
                            $signalColor = Get-McpIccStatusColor -Severity $signal.Severity
                            New-UDElement -Tag 'article' -Attributes @{ className = 'mcp-icc-signal'; style = @{ '--accent' = $signalColor } } -Content {
                                New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-signal-top' } -Content {
                                    New-UDElement -Tag 'span' -Attributes @{ className = 'mcp-icc-rank' } -Content { 'Signal' }
                                    New-UDElement -Tag 'span' -Attributes @{ className = 'mcp-icc-chip'; style = @{ color = $signalColor } } -Content { [string]$signal.Status }
                                }
                                New-UDElement -Tag 'p' -Attributes @{ className = 'mcp-icc-signal-title' } -Content { [string]$signal.Title }
                                New-UDElement -Tag 'p' -Attributes @{ className = 'mcp-icc-signal-text' } -Content { [string]$signal.Evidence }
                                New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-signal-resource' } -Content { "PSU context: $($signal.Resource)" }
                            }
                        }
                    }
                }

                New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-panels' } -Content {
                    New-UDElement -Tag 'section' -Attributes @{ className = 'mcp-icc-panel' } -Content {
                        New-UDElement -Tag 'h2' -Content { 'PSU Actions' }
                        New-UDTypography -Text 'Safe demo controls are available after triage. They update fake PSU state only.' -Variant 'body1'

                        New-UDElement -Tag 'h3' -Content { 'Available controls' }
                        New-UDElement -Tag 'ol' -Attributes @{ className = 'mcp-icc-list' } -Content {
                            New-UDElement -Tag 'li' -Content { 'Acknowledge Incident updates mcp-icc-state through a PSU script/job.' }
                            New-UDElement -Tag 'li' -Content { 'Reset Demo restores the opening critical state.' }
                            New-UDElement -Tag 'li' -Content { 'Neither control changes a real service.' }
                        }

                        New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-action-row' } -Content {
                            New-UDButton -Text 'Acknowledge Incident' -Variant 'contained' -Color 'warning' -OnClick {
                                $job = Invoke-PSUScript -Name 'mcp-icc-acknowledge-incident.ps1' -Integrated
                                Wait-PSUJob -JobId $job.Id -Timeout 20 -Integrated | Out-Null
                                Invoke-UDRedirect -Url '/apps/mcp-icc' -Native
                            }
                            New-UDButton -Text 'Reset Demo' -Variant 'outlined' -OnClick {
                                $job = Invoke-PSUScript -Name 'mcp-icc-reset-demo.ps1' -Integrated
                                Wait-PSUJob -JobId $job.Id -Timeout 20 -Integrated | Out-Null
                                Invoke-UDRedirect -Url '/apps/mcp-icc' -Native
                            }
                        }

                        New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-job-note' } -Content {
                            New-UDElement -Tag 'strong' -Content { 'Audit trail: ' }
                            New-UDElement -Tag 'span' -Content { [string]$state.LastAction }
                        }
                    }

                    New-UDElement -Tag 'section' -Attributes @{ className = 'mcp-icc-panel' } -Content {
                        New-UDElement -Tag 'h2' -Content { 'Agent Context' }
                        New-UDElement -Tag 'ul' -Attributes @{ className = 'mcp-icc-list' } -Content {
                            New-UDElement -Tag 'li' -Content { 'Resource type: PowerShellUniversal.Dashboard' }
                            New-UDElement -Tag 'li' -Content { 'State: PSU Variable mcp-icc-state' }
                            New-UDElement -Tag 'li' -Content { 'Action script: mcp-icc-acknowledge-incident.ps1' }
                            New-UDElement -Tag 'li' -Content { 'Prompt goal: rank signals before action' }
                        }
                        New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-strip' } -Content {
                            New-UDElement -Tag 'span' -Attributes @{ className = 'mcp-icc-chip' } -Content { 'list_resource_types' }
                            New-UDElement -Tag 'span' -Attributes @{ className = 'mcp-icc-chip' } -Content { 'list_resources' }
                            New-UDElement -Tag 'span' -Attributes @{ className = 'mcp-icc-chip' } -Content { 'command_help' }
                            New-UDElement -Tag 'span' -Attributes @{ className = 'mcp-icc-chip' } -Content { 'reload_resource' }
                        }

                        New-UDElement -Tag 'h3' -Content { 'Hands-on proof' }
                        New-UDTypography -Text 'The agent discovers the app, scripts, and state through MCP, then explains which signal should be handled first and why.' -Variant 'body2'
                    }
                }

                New-UDElement -Tag 'div' -Attributes @{ className = 'mcp-icc-strip' } -Content {
                    New-UDElement -Tag 'span' -Attributes @{ className = 'mcp-icc-chip' } -Content { "Updated: $($state.UpdatedAtUtc)" }
                    New-UDElement -Tag 'span' -Attributes @{ className = 'mcp-icc-chip' } -Content { 'No real service changes' }
                    New-UDElement -Tag 'span' -Attributes @{ className = 'mcp-icc-chip' } -Content { 'Custom calls kept under 25 seconds' }
                    New-UDElement -Tag 'span' -Attributes @{ className = 'mcp-icc-chip' } -Content { 'Dashboard redirects after job completion' }
                }
            }
        }
    }
}
'@

$appScriptBlock = [scriptblock]::Create($appContent)

function New-McpIccDemoApp {
    param([scriptblock]$Content)

    $lastError = $null
    foreach ($attempt in 1..3) {
        try {
            New-PSUApp -Name 'MCP Incident Command Center' -BaseUrl '/apps/mcp-icc' -Content $Content -Description 'MCP Incident Command Center community demo add-on for PSU 2026.2.x.' -ComputerName $server -AppToken $token | Out-Null
            return [pscustomobject]@{
                Created = $true
                Attempts = $attempt
            }
        }
        catch {
            $lastError = $_
            if ($attempt -ge 3) {
                break
            }

            Invoke-McpIccResourceReload -ResourceType 'PowerShellUniversal.Dashboard'
            Start-Sleep -Seconds (2 * $attempt)
        }
    }

    throw $lastError
}

$existingApp = Get-PSUApp -ComputerName $server -AppToken $token | Where-Object { $_.BaseUrl -eq '/apps/mcp-icc' -or $_.Name -eq 'MCP Incident Command Center' }
if ($existingApp) {
    foreach ($app in @($existingApp)) {
        Remove-PSUApp -Id $app.Id -ComputerName $server -AppToken $token | Out-Null
    }
    Invoke-McpIccResourceReload -ResourceType 'PowerShellUniversal.Dashboard'
    Start-Sleep -Seconds 2
    $appCreate = New-McpIccDemoApp -Content $appScriptBlock
    $appAction = 'recreated'
}
else {
    $appCreate = New-McpIccDemoApp -Content $appScriptBlock
    $appAction = 'created'
}

[pscustomobject]@{
    GeneratedAtUtc = (Get-Date).ToUniversalTime().ToString('o')
    ServerUrl      = $server
    McpUrl         = "$($server.TrimEnd('/'))/api/v1/mcp"
    Variable       = $variableAction
    Scripts        = $scriptActions
    App            = $appAction
    AppCreateAttempts = $appCreate.Attempts
    AppUrl         = "$($server.TrimEnd('/'))/apps/mcp-icc"
} | ConvertTo-Json -Depth 8
