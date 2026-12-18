param(
    [Parameter(Mandatory = $true)][string]$Label,
    [Parameter(Mandatory = $true)][string]$Device,
    [int]$Runs = 3,
    [string]$Adb = "$env:LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe"
)

# Requires a normal app profile build with --dart-define=STARTUP_TRACE=true.
# Keeps existing accounts and app data. Saves metrics only, never raw logcat.
$ErrorActionPreference = 'Stop'
if ($Label -notmatch '^[a-zA-Z0-9_-]+$') { throw 'Invalid measurement label.' }
if ($Runs -lt 1 -or $Runs -gt 10) { throw 'Choose 1 to 10 launches.' }
$samples = @()
for ($run = 1; $run -le $Runs; $run++) {
    $power = & $Adb -s $Device shell dumpsys power
    $window = & $Adb -s $Device shell dumpsys window
    if (-not ($power -match 'mWakefulness=Awake') -or
        ($window -match 'mDreamingLockscreen=true|mShowingLockscreen=true')) {
        throw 'Unlock the phone and keep it awake; locked launches are invalid.'
    }
    & $Adb -s $Device shell am force-stop com.dabroker.app
    if ($LASTEXITCODE -ne 0) { throw 'Unable to stop the previous app process.' }
    # The timestamp and launch use the same device clock as logcat.
    $launch = & $Adb -s $Device shell 'date +%s%N; am start -W -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n com.dabroker.app/com.example.broker_app.MainActivity'
    if ($LASTEXITCODE -ne 0) { throw 'Android launch failed.' }
    $startNs = $launch | Where-Object { $_ -match '^\d{19}\s*$' } | Select-Object -First 1
    if (-not $startNs) { throw 'Device did not provide a nanosecond epoch timestamp.' }
    $startSeconds = [decimal]$startNs / 1000000000
    $phases = @{}
    $readySeconds = $null
    $deadline = (Get-Date).AddSeconds(40)
    while ((Get-Date) -lt $deadline -and $null -eq $readySeconds) {
        $lines = & $Adb -s $Device logcat -d -t 1200 -v epoch -s flutter:I
        foreach ($line in $lines) {
            if ($line -match '^\s*(\d+\.\d+)\s+.*STARTUP_METRIC (\{.*\})') {
                $stamp = [decimal]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture)
                if ($stamp -lt $startSeconds) { continue }
                $metric = $Matches[2] | ConvertFrom-Json
                $phases[$metric.phase] = [math]::Round($metric.elapsed_us / 1000, 1)
                if ($metric.phase -eq 'ready_frame') { $readySeconds = $stamp }
            }
        }
        if ($null -eq $readySeconds) { Start-Sleep -Milliseconds 250 }
    }
    if ($null -eq $readySeconds) { throw 'No usable-screen marker; discard this launch.' }
    $window = & $Adb -s $Device shell dumpsys window
    if (-not ($window -match 'mCurrentFocus=.*com.dabroker.app') -or
        ($window -match 'mDreamingLockscreen=true|mShowingLockscreen=true')) {
        throw 'App was obscured or locked; discard this launch.'
    }
    $androidFirstFrame = ($launch | Select-String '^TotalTime: (\d+)').Matches.Groups[1].Value
    $sample = [ordered]@{
        run = $run
        android_first_display_ms = [int]$androidFirstFrame
        launch_to_ready_ms = [math]::Round(($readySeconds - $startSeconds) * 1000, 1)
        dart_phases_ms = $phases
    }
    $samples += $sample
    $sample | ConvertTo-Json -Depth 4 -Compress | Write-Output
}
$output = Join-Path $PSScriptRoot "../.dart_tool/startup_$Label.json"
$samples | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $output
