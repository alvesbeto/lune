# Luni Lazarus installer (Windows stub). Spec 11 P2 — use detect + lazbuild manually until P3 GUI.
param(
  [string]$LazarusDir = $env:LAZARUS_DIR
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)

if (-not $LazarusDir) {
  $candidates = @(
    "${env:ProgramFiles}\Lazarus",
    "${env:ProgramFiles(x86)}\Lazarus"
  )
  foreach ($c in $candidates) {
    if (Test-Path (Join-Path $c "lazbuild.exe")) { $LazarusDir = $c; break }
  }
}
if (-not $LazarusDir) { throw "Set -LazarusDir or LAZARUS_DIR to your Lazarus folder." }

$Lazbuild = Join-Path $LazarusDir "lazbuild.exe"
if (-not (Test-Path $Lazbuild)) { throw "lazbuild not found: $Lazbuild" }

& $Lazbuild --lazarusdir=$LazarusDir (Join-Path $Root "lunilib.lpk")
& $Lazbuild --lazarusdir=$LazarusDir (Join-Path $Root "packages\luni_components\luni_components.lpk")
& $Lazbuild --lazarusdir=$LazarusDir (Join-Path $Root "packages\luni_design\luni_design.lpk")

$templateSrc = Join-Path $Root "packages\ide\project_templates\luni_application"
$templateDest = Join-Path $env:APPDATA "Lazarus\project_templates\luni_application"
New-Item -ItemType Directory -Force -Path $templateDest | Out-Null
Copy-Item -Path (Join-Path $templateSrc "*") -Destination $templateDest -Recurse -Force

Write-Host "Done. Open Lazarus, install LuniDesign.lpk, rebuild IDE if prompted."