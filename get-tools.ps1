# Downloads and builds the tools the build needs into .\toolchain (not committed):
#   - luajit-decompiler-v2 (marsinator358)  -> toolchain\luajit-decompiler-v2.exe
#   - LuaJIT 2.0 (v2.0 branch, bytecode v1 = same format as the game's 2.0.3)
#     built 32-bit with MSVC                  -> toolchain\luajit\luajit.exe (+ jit\*.lua)
# Requires: Visual Studio with the C++ workload (for MSVC).
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$tc = Join-Path $root 'toolchain'
$dl = Join-Path $tc 'downloads'
New-Item -ItemType Directory -Force $tc, $dl, "$tc\luajit\jit" | Out-Null

$dec = Join-Path $tc 'luajit-decompiler-v2.exe'
if (-not (Test-Path $dec)) {
    Invoke-WebRequest 'https://github.com/marsinator358/luajit-decompiler-v2/releases/download/Mar_24_2024/luajit-decompiler-v2.exe' -OutFile $dec
}

if (-not (Test-Path "$tc\luajit\luajit.exe")) {
    $zip = Join-Path $dl 'luajit-v2.0.zip'
    Invoke-WebRequest 'https://github.com/LuaJIT/LuaJIT/archive/refs/heads/v2.0.zip' -OutFile $zip
    Expand-Archive $zip $dl -Force
    $src = Join-Path $dl 'LuaJIT-2.0\src'
    if (-not (Select-String -Path "$src\lj_bcdump.h" -Pattern '#define BCDUMP_VERSION\s+1\b' -Quiet)) {
        throw 'Downloaded LuaJIT is not bytecode version 1 (2.0.x); refusing to build.'
    }

    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vs) { throw 'Visual Studio with C++ tools not found.' }
    $bat = Join-Path $dl 'build_luajit.bat'
    Set-Content $bat -Encoding ascii -Value @"
@echo off
call "$vs\VC\Auxiliary\Build\vcvarsall.bat" x86 >nul
set NoDefaultCurrentDirectoryInExePath=
cd /d "$src"
set PATH=$src;$src\host;%PATH%
call "$src\msvcbuild.bat" static
"@
    cmd /c $bat
    if (-not (Test-Path "$src\luajit.exe")) { throw 'LuaJIT build failed.' }
    Copy-Item "$src\luajit.exe" "$tc\luajit\"
    Copy-Item "$src\jit\*.lua" "$tc\luajit\jit\"
}

Write-Host 'Toolchain ready in .\toolchain'
