param(
    [string]$IdentityName = "KevinCourbet.KeyRemap",
    [string]$Publisher = "CN=E7449C3B-2753-4F65-AE20-E4DF9A2107A7",
    [string]$PublisherDisplayName = "Kevin Courbet",
    [switch]$SelfSign
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root

$plistRaw = Get-Content -LiteralPath "Info.plist" -Raw
if ($plistRaw -match '<key>CFBundleShortVersionString</key>\s*<string>([^<]+)</string>') {
    $version = $Matches[1].Trim()
} else {
    throw "Could not read CFBundleShortVersionString from Info.plist."
}

$blood = Get-Command blood.exe -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
if (-not $blood) {
    $candidate = Join-Path $env:LOCALAPPDATA "Programs\Blood\bin\blood.exe"
    if (Test-Path -LiteralPath $candidate) { $blood = $candidate }
}
if (-not $blood) { throw "blood.exe not found. Install Blood 0.0.22 for Windows." }

if (-not $env:BLOOD_CC -and -not (Get-Command clang.exe -ErrorAction SilentlyContinue)) {
    foreach ($cc in @(
        (Join-Path $env:LOCALAPPDATA "Programs\LLVM\bin\clang.exe"),
        "C:\Program Files\LLVM\bin\clang.exe"
    )) {
        if (Test-Path -LiteralPath $cc) {
            $env:BLOOD_CC = $cc
            $env:PATH = "$(Split-Path -Parent $cc);$env:PATH"
            break
        }
    }
}

& $blood check
if ($LASTEXITCODE -ne 0) { throw "blood check failed ($LASTEXITCODE)" }
& $blood lint
if ($LASTEXITCODE -ne 0) { throw "blood lint failed ($LASTEXITCODE)" }

New-Item -ItemType Directory -Force -Path "build" | Out-Null
$exe = Join-Path $root "build\KeyRemap.exe"
if (Test-Path -LiteralPath $exe) { Remove-Item -LiteralPath $exe -Force }

& $blood build -o $exe
if ($LASTEXITCODE -ne 0) { throw "blood build failed ($LASTEXITCODE)" }

# Verify PE machine (x64 = 0x8664) and GUI subsystem (WINDOWS_GUI = 2).
$bytes = [System.IO.File]::ReadAllBytes($exe)
$peOffset = [System.BitConverter]::ToInt32($bytes, 0x3C)
$machine = [System.BitConverter]::ToUInt16($bytes, $peOffset + 4)
$subsystem = [System.BitConverter]::ToUInt16($bytes, $peOffset + 24 + 68)
if ($machine -ne 0x8664) { throw ("Expected x64 PE (0x8664), got 0x{0:X4}" -f $machine) }
if ($subsystem -ne 2) { throw "Expected IMAGE_SUBSYSTEM_WINDOWS_GUI (2), got $subsystem" }

# Validate CLI profile checking against the example profile and cross-platform aliases.
& $exe --check (Join-Path $root "examples\config.json")
if ($LASTEXITCODE -ne 0) { throw "KeyRemap --check examples/config.json failed ($LASTEXITCODE)" }

$aliasConfig = Join-Path $env:TEMP "keyremap-alias-check.json"
@'
{
  "mappings": [{ "from": "caps_lock", "to": "left_win" }],
  "taps": [{ "modifier": "right_alt", "key": "return", "timeout_ms": 250 }]
}
'@ | Set-Content -LiteralPath $aliasConfig -Encoding utf8
try {
    & $exe --check $aliasConfig
    if ($LASTEXITCODE -ne 0) { throw "KeyRemap --check alias profile failed ($LASTEXITCODE)" }
} finally {
    Remove-Item -LiteralPath $aliasConfig -Force -ErrorAction SilentlyContinue
}

function Resolve-SdkTool {
    param([string]$ToolName)
    $cmd = Get-Command $ToolName -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
    if ($cmd) { return $cmd }
    $sdkBins = Get-ChildItem -Path "C:\Program Files (x86)\Windows Kits\10\bin\*\x64\$ToolName" -ErrorAction SilentlyContinue |
        Sort-Object FullName -Descending
    if ($sdkBins) { return $sdkBins[0].FullName }
    throw "$ToolName not found. Install the Windows 10/11 SDK."
}

$makepri = Resolve-SdkTool "makepri.exe"
$makeappx = Resolve-SdkTool "makeappx.exe"

# Stage MSIX package layout with the 45-file Store visual asset matrix.
$stage = Join-Path $root "build\msix-stage"
if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path (Join-Path $stage "Assets") | Out-Null

Copy-Item -LiteralPath $exe -Destination (Join-Path $stage "KeyRemap.exe")
Copy-Item -LiteralPath "LICENSE" -Destination (Join-Path $stage "LICENSE")
Copy-Item -Path "windows\Assets\*.png" -Destination (Join-Path $stage "Assets\")

$manifestPath = Join-Path $stage "AppxManifest.xml"
$manifest = Get-Content -LiteralPath "windows\AppxManifest.xml" -Raw
$manifest = $manifest.Replace("__IDENTITY_NAME__", $IdentityName)
$manifest = $manifest.Replace("__PUBLISHER__", $Publisher)
$manifest = $manifest.Replace("__PUBLISHER_DISPLAY_NAME__", $PublisherDisplayName)
$manifest = $manifest.Replace("__VERSION__", $version)
[System.IO.File]::WriteAllText($manifestPath, $manifest, (New-Object System.Text.UTF8Encoding($false)))

# Build a single resources.pri (strip <packaging> so makepri emits one standalone PRI file).
$priCfg = Join-Path $root "build\priconfig.xml"
if (Test-Path -LiteralPath $priCfg) { Remove-Item -LiteralPath $priCfg -Force }
& $makepri createconfig /cf $priCfg /dq en-US /pv 10.0.0 /o
if ($LASTEXITCODE -ne 0) { throw "makepri createconfig failed ($LASTEXITCODE)" }

$priXml = [xml](Get-Content -LiteralPath $priCfg -Raw)
foreach ($node in @($priXml.SelectNodes("//packaging"))) {
    [void]$node.ParentNode.RemoveChild($node)
}
$priXml.Save($priCfg)

$priOut = Join-Path $stage "resources.pri"
& $makepri new /pr $stage /cf $priCfg /mn $manifestPath /of $priOut /o
if ($LASTEXITCODE -ne 0) { throw "makepri new failed ($LASTEXITCODE)" }
Remove-Item -LiteralPath $priCfg -Force -ErrorAction SilentlyContinue

$msix = Join-Path $root "build\KeyRemap-$version-Windows-x64.msix"
if (Test-Path -LiteralPath $msix) { Remove-Item -LiteralPath $msix -Force }
& $makeappx pack /d $stage /p $msix /o
if ($LASTEXITCODE -ne 0) { throw "makeappx pack failed ($LASTEXITCODE)" }

if ($SelfSign) {
    $signtool = Resolve-SdkTool "signtool.exe"
    $cert = New-SelfSignedCertificate -Type Custom -Subject $Publisher -KeyUsage DigitalSignature `
        -FriendlyName "KeyRemap Dev Signing" -CertStoreLocation "Cert:\CurrentUser\My" `
        -TextExtension @("2.5.29.37={text}1.3.6.1.5.5.7.3.3", "2.5.29.19={text}")
    & $signtool sign /fd SHA256 /sha1 $cert.Thumbprint $msix
    if ($LASTEXITCODE -ne 0) { throw "signtool failed ($LASTEXITCODE)" }
}

# Also package a portable ZIP for direct Windows distribution.
$zipStage = Join-Path $root "build\zip-stage"
if (Test-Path -LiteralPath $zipStage) { Remove-Item -LiteralPath $zipStage -Recurse -Force }
New-Item -ItemType Directory -Force -Path $zipStage | Out-Null
Copy-Item -LiteralPath $exe -Destination (Join-Path $zipStage "KeyRemap.exe")
Copy-Item -LiteralPath "LICENSE" -Destination (Join-Path $zipStage "LICENSE")
$zip = Join-Path $root "build\KeyRemap-$version-Windows-x64.zip"
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
Compress-Archive -Path (Join-Path $zipStage "*") -DestinationPath $zip

foreach ($artifact in @($msix, $zip)) {
    $hash = (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash.ToLowerInvariant()
    $name = Split-Path -Leaf $artifact
    "$hash  $name" | Set-Content -LiteralPath "$artifact.sha256" -Encoding ascii
}

Write-Host "Built $msix and $zip"
