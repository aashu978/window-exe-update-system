# build_release.ps1
# This script builds the complete release package including the updater helper.
# Run this instead of raw "flutter build" to ensure the updater is included.

param(
    [string]$Version = "1.0.0"
)

Write-Host "========================================" -ForegroundColor Cyan
Write-Host " Building MyApp v$Version Release" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

$ErrorActionPreference = "Stop"
$projectRoot = $PSScriptRoot

# Step 1: Build the C# updater helper (AOT native)
Write-Host "`n[1/4] Building updater_helper.exe (AOT)..." -ForegroundColor Yellow
Push-Location "$projectRoot\updater_helper"
dotnet publish -c Release -r win-x64
Pop-Location

# Step 2: Build the C# launcher (AOT native)
Write-Host "`n[2/4] Building launcher.exe (AOT)..." -ForegroundColor Yellow
Push-Location "$projectRoot\launcher"
dotnet publish -c Release -r win-x64
Pop-Location

# Step 3: Build Flutter
Write-Host "`n[3/4] Building Flutter app..." -ForegroundColor Yellow
Push-Location $projectRoot
flutter build windows --release
Pop-Location

# Step 4: Copy the updater into the Release folder
Write-Host "`n[4/4] Assembling release package..." -ForegroundColor Yellow
$releaseDir = "$projectRoot\build\windows\x64\runner\Release"
$updaterDir = "$releaseDir\Updater"
New-Item -ItemType Directory -Path $updaterDir -Force | Out-Null
Copy-Item "$projectRoot\updater_helper\bin\Release\net10.0\win-x64\publish\updater_helper.exe" "$updaterDir\" -Force

Write-Host "`n========================================" -ForegroundColor Green
Write-Host " Build Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green
Write-Host "Flutter app + updater at: $releaseDir"
Write-Host "Launcher at: $projectRoot\launcher\bin\Release\net10.0\win-x64\publish\launcher.exe"
Write-Host ""
Write-Host "To create a distributable zip:" -ForegroundColor Cyan
Write-Host "  Compress-Archive -Path `"$releaseDir\*`" -DestinationPath `"C:\temp\update_v$Version.zip`""
Write-Host ""
Write-Host "To get the checksum:" -ForegroundColor Cyan
Write-Host "  (Get-FileHash `"C:\temp\update_v$Version.zip`" -Algorithm SHA256).Hash.ToLower()"
