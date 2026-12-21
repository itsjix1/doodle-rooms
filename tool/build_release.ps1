<#
.SYNOPSIS
  The one way to build the Android release files of Doodle Rooms.

.DESCRIPTION
  1. Checks that env.json exists and that every required key has a value, and
     that android/key.properties exists (release builds must not fall back to
     the debug key).
  2. Builds the per-ABI APKs, the universal APK and the app bundle, all with
     --dart-define-from-file=env.json.
  3. Verifies every APK and the bundle:
       - each lib/*/libapp.so contains the SUPABASE_URL host and the
         GOOGLE_WEB_CLIENT_ID from env.json (so the configuration was compiled in),
       - the expected ABIs are present,
       - version code and version name match pubspec.yaml,
       - the signature is valid and made with the upload key.
  4. Only when every check passes, copies the release files to -OutputDir with
     their stable names. Nothing is copied if any check fails.

  It never prints the contents of env.json or key.properties: only OK or FAIL
  per check.

.PARAMETER OutputDir
  Folder that receives doodle-rooms-arm64.apk, doodle-rooms-armv7.apk,
  doodle-rooms-universal.apk and doodle-rooms.aab. Other files in it are kept.

.PARAMETER VerifyOnly
  Skip the builds and only check the files already in build/app/outputs.
  Nothing is copied.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tool\build_release.ps1 -OutputDir D:\releases\v1.2.3
#>
[CmdletBinding()]
param(
    [string] $OutputDir,
    [switch] $VerifyOnly
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$script:failures = 0

function Write-Check([string] $name, [bool] $ok) {
    if ($ok) {
        Write-Host ("  OK    " + $name) -ForegroundColor Green
    } else {
        Write-Host ("  FAIL  " + $name) -ForegroundColor Red
        $script:failures++
    }
}

function Stop-Release([string] $message) {
    Write-Host ""
    Write-Host ("ERROR: " + $message) -ForegroundColor Red
    Write-Host "Nothing was copied." -ForegroundColor Red
    exit 1
}

# Runs a native program and returns its output lines (stdout and stderr) and
# exit code, without letting Windows PowerShell turn stderr into errors.
function Invoke-Native([string] $exe, [string[]] $arguments) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $lines = & $exe @arguments 2>&1 | ForEach-Object { "$_" }
        return @{ Output = @($lines); ExitCode = $LASTEXITCODE }
    } finally {
        $ErrorActionPreference = $previous
    }
}

function Find-Tool([string[]] $candidates, [string] $what) {
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate)) { return $candidate }
    }
    Stop-Release "$what not found."
}

# --- 1. Configuration --------------------------------------------------------

Write-Host "Configuration"

$envPath = Join-Path $root 'env.json'
if (-not (Test-Path -LiteralPath $envPath)) {
    Stop-Release "env.json is missing. Copy env.example.json to env.json and fill it in."
}
try {
    $envConfig = Get-Content -LiteralPath $envPath -Raw -Encoding UTF8 | ConvertFrom-Json
} catch {
    # The parser message can quote the file, so it is not shown.
    Stop-Release "env.json is not valid JSON."
}

$requiredKeys = @('SUPABASE_URL', 'SUPABASE_PUBLISHABLE_KEY', 'GOOGLE_WEB_CLIENT_ID')
foreach ($key in $requiredKeys) {
    $property = $envConfig.PSObject.Properties[$key]
    $hasValue = ($null -ne $property) -and ($property.Value -is [string]) -and ($property.Value.Trim() -ne '')
    Write-Check "env.json has $key" $hasValue
}
if ($script:failures -gt 0) { Stop-Release "env.json is incomplete." }

$supabaseUri = $null
$validUrl = [Uri]::TryCreate($envConfig.SUPABASE_URL.Trim(), [UriKind]::Absolute, [ref] $supabaseUri) -and
    ($supabaseUri.Scheme -eq 'https') -and ($supabaseUri.Host -ne '')
Write-Check "SUPABASE_URL is an https URL" $validUrl
if (-not $validUrl) { Stop-Release "SUPABASE_URL in env.json is not an https URL." }

$supabaseHost = $supabaseUri.Host
$googleClientId = $envConfig.GOOGLE_WEB_CLIENT_ID.Trim()

$keyPropertiesPath = Join-Path $root 'android\key.properties'
$keyProperties = @{}
if (Test-Path -LiteralPath $keyPropertiesPath) {
    foreach ($line in Get-Content -LiteralPath $keyPropertiesPath -Encoding UTF8) {
        $trimmed = $line.Trim()
        if ($trimmed -eq '' -or $trimmed.StartsWith('#') -or $trimmed.StartsWith('!')) { continue }
        $separator = $trimmed.IndexOf('=')
        if ($separator -lt 1) { continue }
        $value = $trimmed.Substring($separator + 1).Trim() -replace '\\:', ':' -replace '\\\\', '\'
        $keyProperties[$trimmed.Substring(0, $separator).Trim()] = $value
    }
}
foreach ($key in @('storeFile', 'storePassword', 'keyAlias', 'keyPassword')) {
    Write-Check "android/key.properties has $key" ($keyProperties.ContainsKey($key) -and $keyProperties[$key] -ne '')
}
if ($script:failures -gt 0) {
    Stop-Release "android/key.properties is missing or incomplete; the build would be signed with the debug key."
}
$keystorePath = $keyProperties['storeFile']
if (-not [IO.Path]::IsPathRooted($keystorePath)) {
    $keystorePath = Join-Path (Join-Path $root 'android\app') $keystorePath
}
Write-Check "upload keystore exists" (Test-Path -LiteralPath $keystorePath)
if ($script:failures -gt 0) { Stop-Release "The keystore named in android/key.properties does not exist." }

$pubspecVersion = Select-String -LiteralPath (Join-Path $root 'pubspec.yaml') -Pattern '^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)\s*$'
if (-not $pubspecVersion) { Stop-Release "pubspec.yaml has no version of the form x.y.z+code." }
$versionName = $pubspecVersion.Matches[0].Groups[1].Value
$versionCode = $pubspecVersion.Matches[0].Groups[2].Value
Write-Host "  Version $versionName ($versionCode)"

# --- Tools -------------------------------------------------------------------

$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } elseif ($env:ANDROID_SDK_ROOT) { $env:ANDROID_SDK_ROOT } else { Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
$buildTools = Get-ChildItem -LiteralPath (Join-Path $sdk 'build-tools') -Directory -ErrorAction SilentlyContinue |
    Sort-Object { try { [version] $_.Name } catch { [version] '0.0' } } -Descending |
    Select-Object -First 1
if (-not $buildTools) { Stop-Release "Android build-tools not found under $sdk." }
$aapt2 = Find-Tool @((Join-Path $buildTools.FullName 'aapt2.exe')) 'aapt2'
$apksigner = Find-Tool @((Join-Path $buildTools.FullName 'apksigner.bat')) 'apksigner'
$javaHomes = @($env:JAVA_HOME, 'C:\Program Files\Android\Android Studio\jbr')
$keytool = Find-Tool @($javaHomes | Where-Object { $_ } | ForEach-Object { Join-Path $_ 'bin\keytool.exe' }) 'keytool (set JAVA_HOME)'
# apksigner needs Java too.
$env:JAVA_HOME = Split-Path -Parent (Split-Path -Parent $keytool)

# SHA-256 of the upload certificate. The password goes through an environment
# variable of this process only, never through the command line or the output.
function Get-Fingerprints([string[]] $lines) {
    $found = @()
    foreach ($line in $lines) {
        if ($line -match 'SHA-?256[^:]*:\s*([0-9A-Fa-f:]{64,95})\s*$') {
            $found += ($Matches[1] -replace ':', '').ToLowerInvariant()
        }
    }
    return , $found
}

$env:DOODLE_ROOMS_STOREPASS = $keyProperties['storePassword']
try {
    $keytoolResult = Invoke-Native $keytool @('-list', '-v', '-keystore', $keystorePath, '-alias', $keyProperties['keyAlias'], '-storepass:env', 'DOODLE_ROOMS_STOREPASS')
} finally {
    Remove-Item Env:\DOODLE_ROOMS_STOREPASS -ErrorAction SilentlyContinue
}
$uploadFingerprints = Get-Fingerprints $keytoolResult.Output
$uploadFingerprint = if ($uploadFingerprints.Count -gt 0) { $uploadFingerprints[0] } else { $null }
Write-Check "upload certificate read from the keystore" (($keytoolResult.ExitCode -eq 0) -and $uploadFingerprint)
if ($script:failures -gt 0) { Stop-Release "Could not read the upload certificate." }

# --- 2. Build ----------------------------------------------------------------

$apkDir = Join-Path $root 'build\app\outputs\flutter-apk'
$bundlePath = Join-Path $root 'build\app\outputs\bundle\release\app-release.aab'

if (-not $VerifyOnly) {
    # Old files must never be mistaken for the new ones.
    Get-ChildItem -LiteralPath $apkDir -Filter '*release.apk*' -ErrorAction SilentlyContinue | Remove-Item -Force
    if (Test-Path -LiteralPath $bundlePath) { Remove-Item -LiteralPath $bundlePath -Force }

    $builds = @(
        @('build', 'apk', '--release', '--split-per-abi', '--dart-define-from-file=env.json'),
        @('build', 'apk', '--release', '--dart-define-from-file=env.json'),
        @('build', 'appbundle', '--release', '--dart-define-from-file=env.json')
    )
    foreach ($arguments in $builds) {
        Write-Host ""
        Write-Host ("flutter " + ($arguments -join ' '))
        & flutter @arguments
        if ($LASTEXITCODE -ne 0) { Stop-Release "flutter $($arguments[1]) failed." }
    }
}

# --- 3. Verify ---------------------------------------------------------------

$latin1 = [Text.Encoding]::GetEncoding(28591)

# Checks every libapp.so in the archive. Returns the ABIs found.
function Test-Libapp([string] $archivePath, [string] $libPrefix, [string] $label) {
    $abis = @()
    $hostOk = $true
    $clientOk = $true
    $zip = [IO.Compression.ZipFile]::OpenRead($archivePath)
    try {
        $entries = @($zip.Entries | Where-Object { $_.FullName -match ('^' + [regex]::Escape($libPrefix) + '([^/]+)/libapp\.so$') })
        foreach ($entry in $entries) {
            $null = $entry.FullName -match ('^' + [regex]::Escape($libPrefix) + '([^/]+)/libapp\.so$')
            $abis += $Matches[1]
            $buffer = New-Object IO.MemoryStream
            $stream = $entry.Open()
            try { $stream.CopyTo($buffer) } finally { $stream.Dispose() }
            $text = $latin1.GetString($buffer.ToArray())
            $buffer.Dispose()
            if (-not $text.Contains($supabaseHost)) { $hostOk = $false }
            if (-not $text.Contains($googleClientId)) { $clientOk = $false }
        }
        if ($entries.Count -eq 0) { $hostOk = $false; $clientOk = $false }
    } finally {
        $zip.Dispose()
    }
    Write-Check "$label libapp.so contains the SUPABASE_URL host" $hostOk
    Write-Check "$label libapp.so contains the GOOGLE_WEB_CLIENT_ID" $clientOk
    return , $abis
}

function Test-Abis([string] $label, [string[]] $found, [string[]] $expected) {
    $same = (@($found | Sort-Object) -join ',') -eq (@($expected | Sort-Object) -join ',')
    Write-Check "$label has ABIs $($expected -join ', ')" $same
}

function Test-Version($badging) {
    $package = $badging.Output | Where-Object { $_ -like 'package:*' } | Select-Object -First 1
    Write-Check "version code is $versionCode" (($badging.ExitCode -eq 0) -and ($package -match "versionCode='$versionCode'"))
    Write-Check "version name is $versionName" (($badging.ExitCode -eq 0) -and ($package -match "versionName='$([regex]::Escape($versionName))'"))
}

$apks = @(
    @{ File = 'app-arm64-v8a-release.apk';   Release = 'doodle-rooms-arm64.apk';     Abis = @('arm64-v8a') },
    @{ File = 'app-armeabi-v7a-release.apk'; Release = 'doodle-rooms-armv7.apk';     Abis = @('armeabi-v7a') },
    @{ File = 'app-release.apk';             Release = 'doodle-rooms-universal.apk'; Abis = @('arm64-v8a', 'armeabi-v7a', 'x86_64') }
)

foreach ($apk in $apks) {
    $path = Join-Path $apkDir $apk.File
    $label = $apk.Release
    Write-Host ""
    Write-Host $label
    if (-not (Test-Path -LiteralPath $path)) {
        Write-Check "$($apk.File) was built" $false
        continue
    }

    $abis = Test-Libapp $path 'lib/' $label
    Test-Abis $label $abis $apk.Abis

    Test-Version (Invoke-Native $aapt2 @('dump', 'badging', $path))

    $signature = Invoke-Native $apksigner @('verify', '--print-certs', $path)
    $signers = Get-Fingerprints $signature.Output
    Write-Check "signature is valid" ($signature.ExitCode -eq 0)
    Write-Check "signed only with the upload key" (($signers.Count -eq 1) -and ($signers[0] -eq $uploadFingerprint))
}

Write-Host ""
Write-Host "doodle-rooms.aab"
if (Test-Path -LiteralPath $bundlePath) {
    $abis = Test-Libapp $bundlePath 'base/lib/' 'doodle-rooms.aab'
    Test-Abis 'doodle-rooms.aab' $abis @('arm64-v8a', 'armeabi-v7a', 'x86_64')

    # aapt2 cannot read a bundle, but it reads its base module (manifest and
    # resources in protobuf form) when they are put into an APK layout.
    $protoApk = Join-Path ([IO.Path]::GetTempPath()) ("doodle-rooms-base-" + [guid]::NewGuid().ToString('N') + '.apk')
    $bundle = [IO.Compression.ZipFile]::OpenRead($bundlePath)
    try {
        $proto = [IO.Compression.ZipFile]::Open($protoApk, 'Create')
        try {
            foreach ($pair in @(@('base/manifest/AndroidManifest.xml', 'AndroidManifest.xml'), @('base/resources.pb', 'resources.pb'))) {
                $source = $bundle.GetEntry($pair[0])
                if (-not $source) { continue }
                $reader = $source.Open()
                $writer = $proto.CreateEntry($pair[1]).Open()
                try { $reader.CopyTo($writer) } finally { $reader.Dispose(); $writer.Dispose() }
            }
        } finally {
            $proto.Dispose()
        }
    } finally {
        $bundle.Dispose()
    }
    try {
        Test-Version (Invoke-Native $aapt2 @('dump', 'badging', $protoApk))
    } finally {
        Remove-Item -LiteralPath $protoApk -Force -ErrorAction SilentlyContinue
    }

    $jarCert = Invoke-Native $keytool @('-printcert', '-jarfile', $bundlePath)
    $signers = Get-Fingerprints $jarCert.Output
    Write-Check "signed only with the upload key" (($jarCert.ExitCode -eq 0) -and ($signers.Count -eq 1) -and ($signers[0] -eq $uploadFingerprint))
} else {
    Write-Check "app-release.aab was built" $false
}

Write-Host ""
if ($script:failures -gt 0) {
    Stop-Release "$($script:failures) check(s) failed."
}
Write-Host "All checks passed." -ForegroundColor Green

# --- 4. Copy -----------------------------------------------------------------

if ($VerifyOnly -or -not $OutputDir) {
    Write-Host "Nothing copied (no -OutputDir)."
    exit 0
}

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
foreach ($apk in $apks) {
    Copy-Item -LiteralPath (Join-Path $apkDir $apk.File) -Destination (Join-Path $OutputDir $apk.Release) -Force
}
Copy-Item -LiteralPath $bundlePath -Destination (Join-Path $OutputDir 'doodle-rooms.aab') -Force
Write-Host "Copied to $OutputDir"
foreach ($name in @($apks | ForEach-Object { $_.Release }) + 'doodle-rooms.aab') {
    Write-Host ("  " + $name)
}
exit 0
