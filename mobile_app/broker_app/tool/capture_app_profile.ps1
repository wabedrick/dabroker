param(
    [string]$Label = 'sample',
    [string]$RunLog = (Join-Path $PSScriptRoot '../.dart_tool/device_suite_run.log'),
    [int]$TimeoutMinutes = 30,
    [int]$StopAfterScenarios = 0
)

# The VM service URL stays local and is never printed or committed.
$ErrorActionPreference = 'Stop'
if ($Label -notmatch '^[a-zA-Z0-9_-]+$') { throw 'Use letters, numbers, underscores or hyphens for Label.' }
$profileOutput = Join-Path $PSScriptRoot '../.dart_tool'
$profileDeadline = (Get-Date).AddMinutes($TimeoutMinutes)
$profileBase = $null
while ((Get-Date) -lt $profileDeadline) {
    if (Test-Path -LiteralPath $RunLog) {
        foreach ($profileLine in (Get-Content -LiteralPath $RunLog)) {
            if ($profileLine -match '(?i)Dart VM service.*?(http://127\.0\.0\.1:\d+/[^\s]+)') {
                $profileBase = $Matches[1].TrimEnd('/')
                break
            }
        }
    }
    if ($profileBase) { break }
    Start-Sleep -Seconds 1
}
if (-not $profileBase) { throw 'No VM service appeared before the capture deadline.' }
$profileFlags = [Uri]::EscapeDataString('["Dart","Embedder","GC"]')
$null = Invoke-RestMethod -Uri "$profileBase/setVMTimelineFlags?recordedStreams=$profileFlags" -TimeoutSec 15
$null = Invoke-RestMethod -Uri "$profileBase/clearVMTimeline" -TimeoutSec 15
$profileSeen = @{}
Write-Output 'VM timeline capture attached.'
while ((Get-Date) -lt $profileDeadline) {
    $profileLines = Get-Content -LiteralPath $RunLog
    foreach ($profileLine in $profileLines) {
        if ($profileLine -match 'FLOW_PROFILE (\{.*\})') {
            $profileMetric = $Matches[1] | ConvertFrom-Json
            $profileName = $profileMetric.scenario
            if ($profileName -notmatch '^[a-zA-Z0-9_-]+$') { throw 'Invalid scenario name.' }
            if (-not $profileSeen.ContainsKey($profileName)) {
                $profileRpc = Invoke-RestMethod -Uri "$profileBase/getVMTimeline" -TimeoutSec 20
                if ($profileRpc.error) { throw 'The VM rejected timeline capture.' }
                $profileTrace = $profileRpc.result
                if (-not $profileTrace.traceEvents.Count) { throw "No timeline events for $profileName" }
                $profileTrace | ConvertTo-Json -Depth 100 -Compress | Set-Content -LiteralPath (
                    Join-Path $profileOutput "device_${Label}_${profileName}_timeline.json"
                )
                $null = Invoke-RestMethod -Uri "$profileBase/clearVMTimeline" -TimeoutSec 15
                $profileSeen[$profileName] = $true
                Write-Output "Captured: $profileName"
                if ($StopAfterScenarios -gt 0 -and $profileSeen.Count -ge $StopAfterScenarios) {
                    Write-Output "Captured $($profileSeen.Count) requested scenario traces."
                    exit 0
                }
            }
        }
    }
    if ($profileLines -match 'FLOW_DONE') {
        Write-Output "Captured $($profileSeen.Count) scenario traces."
        exit 0
    }
    Start-Sleep -Seconds 1
}
throw 'The suite did not complete before the capture deadline.'
