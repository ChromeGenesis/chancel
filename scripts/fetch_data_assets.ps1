# Requires gh CLI authenticated (gh auth login). Same flow as
# mt5_publisher/build_release.ps1 template.zip download.
param([switch]$Force, [switch]$Check)

$ErrorActionPreference = "Stop"
$ManifestPath = Join-Path $PSScriptRoot "..\assets\data\MANIFEST.json"
$ProjectRoot = Split-Path $PSScriptRoot -Parent
$Manifest = Get-Content $ManifestPath -Raw | ConvertFrom-Json

$failed = @()
foreach ($entry in $Manifest.files) {
  $abs = Join-Path $ProjectRoot ($entry.path -replace "/", [IO.Path]::DirectorySeparatorChar)
  $need = $Force
  $reason = "forced"
  if (-not $need) {
    if (-not (Test-Path $abs)) { $need = $true; $reason = "missing" }
    elseif ((Get-Item $abs).Length -ne $entry.bytes) { $need = $true; $reason = "size mismatch" }
    elseif ((Get-FileHash $abs -Algorithm SHA256).Hash.ToLower() -ne $entry.sha256.ToLower()) { $need = $true; $reason = "sha256 mismatch" }
  }
  if (-not $need) { Write-Host "  [OK] $($entry.path)"; continue }
  if ($Check) { Write-Host "  [MISSING] $($entry.path) ($reason)"; $failed += $entry.path; continue }

  Write-Host "  [SYNC] $($entry.path) ($reason) ..."
  $fname = Split-Path $entry.path -Leaf
  $tmpDir = "$abs.dl"
  New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
  & gh release download $Manifest.release --repo $Manifest.repo --pattern $fname --output (Join-Path $tmpDir $fname) --clobber
  if ($LASTEXITCODE -ne 0) { Write-Error "gh download failed for $fname"; $failed += $entry.path; continue }
  New-Item -ItemType Directory -Force -Path (Split-Path $abs -Parent) | Out-Null
  Move-Item -Force (Join-Path $tmpDir $fname) $abs
  Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue

  $hash = (Get-FileHash $abs -Algorithm SHA256).Hash.ToLower()
  if ($hash -eq $entry.sha256.ToLower()) { Write-Host "  [OK] $($entry.path)" }
  else { Write-Host "  [CORRUPT] $($entry.path)"; $failed += $entry.path }
}

if ($failed.Count -gt 0) { Write-Host "`n$($failed.Count) file(s) missing/corrupt."; exit 1 }
Write-Host "`nAll data assets present and verified."
