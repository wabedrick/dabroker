param(
    [Parameter(Mandatory = $true)][string]$Device,
    [string]$ApiBaseUrl = 'https://dabroker-staging.duckdns.org/api/v1',
    [ValidateSet('staging', 'development', 'production')][string]$Environment = 'staging',
    [string]$Adb = "$env:LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe"
)

# Installs an optimized (AOT, R8-shrunk) release build on a test phone for
# day-to-day use. Debug builds run unoptimized Dart and take ~13 s to open on
# low-end phones, so they are only for hot reload and debugging.
#
# When no release keystore is configured (BROKER_ANDROID_* variables), the APK
# is signed with this computer's Android debug key so it can replace an
# installed debug build without clearing account data. Such an APK is for
# local testing only and must never be distributed.
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')

flutter build apk --release --target-platform android-arm -t lib/main.dart `
    "--dart-define=APP_ENV=$Environment" "--dart-define=API_BASE_URL=$ApiBaseUrl"
if ($LASTEXITCODE -ne 0) { throw 'Release build failed.' }

$apk = 'build/app/outputs/flutter-apk/app-release.apk'
$unsigned = 'build/app/outputs/apk/release/app-release-unsigned.apk'
$releaseSigned = $env:BROKER_ANDROID_KEYSTORE -and $env:BROKER_ANDROID_STORE_PASSWORD -and
    $env:BROKER_ANDROID_KEY_ALIAS -and $env:BROKER_ANDROID_KEY_PASSWORD
if (-not $releaseSigned) {
    if (-not (Test-Path $unsigned)) { throw 'Unsigned release APK not found.' }
    if (-not $env:JAVA_HOME -or -not (Test-Path "$env:JAVA_HOME/bin/java.exe")) {
        $studioJava = 'C:/Program Files/Android/Android Studio/jbr'
        if (-not (Test-Path "$studioJava/bin/java.exe")) {
            throw 'Set JAVA_HOME to a Java installation so the APK can be signed.'
        }
        $env:JAVA_HOME = $studioJava
    }
    $keystore = Join-Path $env:USERPROFILE '.android/debug.keystore'
    if (-not (Test-Path $keystore)) { throw 'Android debug keystore not found.' }
    $buildTools = Get-ChildItem "$env:LOCALAPPDATA/Android/Sdk/build-tools" -Directory |
        Sort-Object { [version]($_.Name -replace '[^0-9.].*$', '') } | Select-Object -Last 1
    $aligned = 'build/app/outputs/apk/release/app-release-aligned.apk'
    & "$($buildTools.FullName)/zipalign.exe" -f -p 4 $unsigned $aligned
    if ($LASTEXITCODE -ne 0) { throw 'zipalign failed.' }
    & "$($buildTools.FullName)/apksigner.bat" sign --ks $keystore `
        --ks-pass pass:android --key-pass pass:android --ks-key-alias androiddebugkey `
        --out $apk $aligned
    if ($LASTEXITCODE -ne 0) { throw 'Signing with the debug key failed.' }
}

# -r replaces the app in place. If the signing key differs from the installed
# app, Android refuses the update; this script never uninstalls or clears data.
& $Adb -s $Device install -r $apk
if ($LASTEXITCODE -ne 0) {
    throw 'Install failed. If the installed app uses a different signing key, it was left untouched.'
}
Write-Output "Installed optimized release build on $Device."
