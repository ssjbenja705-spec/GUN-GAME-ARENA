# build.ps1 — reconstruye TODO GUN GAME de punta a punta:
#   Blender (mapas, escenario del menú, armas) → Lune (modelos de Roblox) → pruebas → Rojo (.rbxl)
#   Opcional: -Audio regenera la voz del presentador (Windows, voz "Raul") y la biblioteca de sonido.
# Uso:  powershell -ExecutionPolicy Bypass -File build.ps1 [-Audio]
param([switch]$Audio)
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$tools = Join-Path $env:LOCALAPPDATA "Temp\nt\bin"   # rojo.exe, lune.exe, luau-lsp.exe
$blender = "C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"
$bo = Join-Path $root "build\blender"
New-Item -ItemType Directory -Force $bo | Out-Null

Write-Host "1/5 Blender: mapas y escenario del menú"
& $blender -b --factory-startup --python "$root\assets\blender\build_maps.py" -- $bo | Select-String "\[GG\]"
Write-Host "2/5 Blender: 20 equipamientos"
& $blender -b --factory-startup --python "$root\assets\blender\build_weapons.py" -- $bo | Select-String "\[GG\]"

if ($Audio) {
  Write-Host "Audio: voz del presentador + síntesis"
  $raw = Join-Path $root "build\audio\voice_raw"; New-Item -ItemType Directory -Force $raw | Out-Null
  & "$root\assets\audio\make_voice.ps1" -Out $raw
  & $blender -b --factory-startup --python "$root\assets\audio\build_audio.py" -- $raw (Join-Path $root "build\audio\out") | Select-String "\[audio\]"
}

Push-Location $root
Write-Host "3/5 Lune: modelos de Roblox"
& "$tools\lune.exe" run tools/build_assets.luau
& "$tools\lune.exe" run tools/gen_map_data.luau
Write-Host "4/5 Pruebas"
& "$tools\lune.exe" run tests/run.luau
if ($LASTEXITCODE -ne 0) { Pop-Location; throw "Pruebas fallidas" }
Write-Host "5/5 Rojo: GunGame.rbxl"
& "$tools\rojo.exe" build default.project.json -o GunGame.rbxl
Pop-Location
Write-Host "Listo: $root\GunGame.rbxl"
