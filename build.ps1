# Builds dist\hd1_tpv.suprx (and dist\hd1_tpv_control.suprx) from:
#   originals\tpv_original_0.bin  - the game's lua/managers/camera_manager.lua bytecode
#   originals\tpv_original_1.bin  - the game's lua/components/input_component.lua bytecode
# (the plugin saves both to ux0:data/ on first run if it finds a version it doesn't know)
# Requires: .\get-tools.ps1 run once, Python 3, VitaSDK (default C:\vitasdk).
param([string]$Version = 'v1.0-beta')
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$tc = Join-Path $root 'toolchain'
$work = Join-Path $root 'work'
$dist = Join-Path $root 'dist'
$sdk = if ($env:VITASDK) { $env:VITASDK } else { 'C:\vitasdk' }
$bin = Join-Path $sdk 'bin'
$lj = Join-Path $tc 'luajit\luajit.exe'
$env:LUA_PATH = "$tc\luajit\?.lua;;"

$scripts = @(
    @{ name = 'lua/managers/camera_manager'; orig = 'tpv_original_0.bin'; patch = 'camera_manager.patch' },
    @{ name = 'lua/components/input_component'; orig = 'tpv_original_1.bin'; patch = 'input_component.patch' }
)

foreach ($t in $lj, (Join-Path $tc 'luajit-decompiler-v2.exe'), "$bin\arm-vita-eabi-gcc.exe") {
    if (-not (Test-Path $t)) { throw "Missing $t - run .\get-tools.ps1 and install VitaSDK." }
}
if (Test-Path $work) { Remove-Item $work -Recurse -Force }
New-Item -ItemType Directory -Force $work, $dist | Out-Null

# 1. Decompile the game's two scripts.
foreach ($s in $scripts) {
    $o = Join-Path $root "originals\$($s.orig)"
    if (-not (Test-Path $o)) { throw "Missing $o (copy it from ux0:data/ on your Vita)." }
    $dst = Join-Path $work "luac\$($s.name).luac"
    New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
    Copy-Item $o $dst
}
New-Item -ItemType Directory -Force "$work\decomp" | Out-Null
cmd /c "`"$tc\luajit-decompiler-v2.exe`" `"$work\luac`" -o `"$work\decomp`" -e luac -s -f < nul"
if ($LASTEXITCODE) { throw 'decompile failed' }

# 2. Apply the mod's patches.
Copy-Item "$work\decomp" "$work\src" -Recurse
foreach ($s in $scripts) {
    python -I "$root\tools\apply_patch.py" "$work\src\$($s.name).lua" "$root\patches\$($s.patch)"
    if ($LASTEXITCODE) { throw "patch $($s.patch) did not apply - your game version differs" }
}

# 3. Offline tests against engine stand-ins.
Push-Location "$work\src"
& $lj "$root\tools\test_tpv.lua"
$testExit = $LASTEXITCODE
Pop-Location
if ($testExit) { throw 'offline tests failed' }

# 3b. Variant without the sky backdrop and fog layers (fallback build).
Copy-Item "$work\src" "$work\src_nosky" -Recurse
$cm = "$work\src_nosky\lua\managers\camera_manager.lua"
$text = [IO.File]::ReadAllText($cm)
foreach ($flag in 'sky', 'fog') {
    $pattern = "`t$flag = true,"
    if ($text.IndexOf($pattern) -lt 0) { throw "could not find '$flag = true,' in camera_manager.lua" }
    $text = $text.Replace($pattern, "`t$flag = false,")
}
[IO.File]::WriteAllText($cm, $text)

# 4. Compile mod, no-sky variant and control (unchanged decompiled scripts) to LuaJIT 2.0 bytecode.
foreach ($set in @(@{ src = "$work\src"; out = "$work\luac_mod" }, @{ src = "$work\src_nosky"; out = "$work\luac_nosky" }, @{ src = "$work\decomp"; out = "$work\luac_control" })) {
    New-Item -ItemType Directory -Force $set.out | Out-Null
    Push-Location $set.src
    foreach ($s in $scripts) {
        & $lj -bg "$($s.name).lua" (Join-Path $set.out "$(Split-Path $s.name -Leaf).luac")
        if ($LASTEXITCODE) { Pop-Location; throw "luajit failed on $($s.name)" }
    }
    Pop-Location
}

# 5. Build the taiHEN plugins.
function Build-Plugin($name, $version, $luacDir) {
    $gen = Join-Path $work "gen_$name"
    New-Item -ItemType Directory -Force $gen | Out-Null
    $pairs = foreach ($s in $scripts) { "$luacDir\$(Split-Path $s.name -Leaf).luac=$root\originals\$($s.orig)" }
    python -I "$root\plugin\gen_scripts.py" "$gen\scripts.h" $version @pairs
    if ($LASTEXITCODE) { throw 'gen_scripts failed' }
    & "$bin\arm-vita-eabi-gcc.exe" '-Wl,-q' -std=gnu17 -Wall -Wextra -Wno-unused-parameter -O2 -mcpu=cortex-a9 -mfpu=neon -mfloat-abi=hard -mthumb `
        -nostartfiles -nostdlib "-I$gen" "$root\plugin\src\main.c" -o "$work\$name.elf" `
        -ltaihen_stub -lSceLibKernel_stub -lSceIofilemgr_stub -lSceKernelModulemgr_stub -lgcc
    if ($LASTEXITCODE) { throw 'compile failed' }
    & "$bin\vita-elf-create.exe" -e "$root\plugin\exports.yml" "$work\$name.elf" "$work\$name.velf"
    if ($LASTEXITCODE) { throw 'vita-elf-create failed' }
    & "$bin\vita-make-fself.exe" -c "$work\$name.velf" "$dist\$name.suprx"
    if ($LASTEXITCODE) { throw 'vita-make-fself failed' }
    Write-Host "Built dist\$name.suprx"
}

Build-Plugin 'hd1_tpv' $Version "$work\luac_mod"
Build-Plugin 'hd1_tpv_nosky' "$Version-nosky" "$work\luac_nosky"
Build-Plugin 'hd1_tpv_control' 'control' "$work\luac_control"
