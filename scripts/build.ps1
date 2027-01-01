param(
    [switch]$SkipZip
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$buildDir = Join-Path $repoRoot "build"
$distDir = Join-Path $repoRoot "dist"

$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vcvars = $null
if (Test-Path $vswhere) {
    $vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($vsPath) {
        $candidate = Join-Path $vsPath "VC\Auxiliary\Build\vcvars64.bat"
        if (Test-Path $candidate) { $vcvars = $candidate }
    }
}
if (-not $vcvars) {
    $found = Get-ChildItem "C:\Program Files\Microsoft Visual Studio","C:\Program Files (x86)\Microsoft Visual Studio" -Recurse -Filter "vcvars64.bat" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { $vcvars = $found.FullName }
}
if (-not $vcvars) {
    throw "Could not locate Visual Studio vcvars64.bat. Install MSVC x64 Build Tools."
}

New-Item -ItemType Directory -Force -Path $buildDir | Out-Null

$batPath = Join-Path $buildDir "run_build.bat"
@"
@echo off
call "$vcvars" >nul
cd /d "$repoRoot"
cl /nologo /std:c++20 /O2 /W4 /utf-8 /EHsc /MT /LD /DWIN32_LEAN_AND_MEAN /DNOMINMAX /DUNICODE /D_UNICODE /Iinclude /Isrc src\steam_presence.cpp src\plugin_main.cpp advapi32.lib /Fe:build\MHWildsSteamPresence.dll /Fo:build\
if errorlevel 1 exit /b 1
cl /nologo /std:c++20 /O2 /W4 /utf-8 /EHsc /MT /DWIN32_LEAN_AND_MEAN /DNOMINMAX /DUNICODE /D_UNICODE /Isrc src\steam_presence.cpp src\test_steam_ipc.cpp advapi32.lib /Fe:build\test_steam_ipc.exe /Fo:build\
if errorlevel 1 exit /b 1
"@ | Set-Content -Path $batPath -Encoding ASCII

& $batPath
if ($LASTEXITCODE -ne 0) {
    throw "MSVC build failed with exit code $LASTEXITCODE"
}

Write-Host "[OK] Built build\MHWildsSteamPresence.dll and build\test_steam_ipc.exe"

if (-not $SkipZip) {
    function Build-Package([string]$IniSource, [string]$ZipName) {
        $stage = Join-Path $distDir "stage"
        if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
        New-Item -ItemType Directory -Force -Path (Join-Path $stage "reframework\plugins") | Out-Null
        New-Item -ItemType Directory -Force -Path (Join-Path $stage "reframework\autorun") | Out-Null
        New-Item -ItemType Directory -Force -Path (Join-Path $stage "reframework\data\MHWildsSteamPresence") | Out-Null

        Copy-Item (Join-Path $buildDir "MHWildsSteamPresence.dll") (Join-Path $stage "reframework\plugins\")
        Copy-Item $IniSource (Join-Path $stage "reframework\data\MHWildsSteamPresence\MHWildsSteamPresence.ini")
        Copy-Item (Join-Path $repoRoot "reframework\autorun\MHWildsSteamPresence.lua") (Join-Path $stage "reframework\autorun\")
        Copy-Item (Join-Path $repoRoot "README.md") $stage
        Copy-Item (Join-Path $repoRoot "LICENSE") $stage

        $zipPath = Join-Path $distDir $ZipName
        if (Test-Path $zipPath) { Remove-Item -Force $zipPath }
        Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $zipPath -Force
        Write-Host "[OK] Packaged $zipPath"
    }

    Build-Package (Join-Path $repoRoot "reframework\plugins\MHWildsSteamPresence.en.ini") "MHWildsSteamPresence-EN.zip"
    Build-Package (Join-Path $repoRoot "reframework\plugins\MHWildsSteamPresence.ini") "MHWildsSteamPresence-ZH.zip"
    Copy-Item (Join-Path $distDir "MHWildsSteamPresence-ZH.zip") (Join-Path $distDir "MHWildsSteamPresence.zip") -Force
}
