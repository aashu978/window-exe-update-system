<#
    build_and_test_update.ps1

    One script for your whole update-testing loop:

      .\build_and_test_update.ps1 -Mode Baseline   # first time: build v1, freeze it, install it
      .\build_and_test_update.ps1 -Mode Update     # after code changes: build v2, zip it, print checksum
      .\build_and_test_update.ps1 -Mode Reset      # wipe test install, put v1 back, ready to test the update

    IMPORTANT FIX vs your manual flow:
    Your old reset_test.ps1 copied from the LIVE build\...\Release folder. That folder gets
    overwritten every time you run "flutter build windows --release", so if you build v2 and
    THEN reset, you were actually re-installing v2, not v1. This script freezes a separate
    permanent copy of v1 (BaselineSnapshot) the first time you run -Mode Baseline, and Reset
    always restores from that frozen copy, never from the live build folder.
#>

param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("Baseline", "Update", "Reset")]
    [string]$Mode
)

$ErrorActionPreference = "Stop"

# ---------------- CONFIG: edit these once, then forget about them ----------------
$ProjectRoot      = "d:\medkart projects\myapp"
$UpdaterProj      = "$ProjectRoot\updater_helper"
$LauncherProj     = "$ProjectRoot\launcher"
$ReleaseDir       = "$ProjectRoot\build\windows\x64\runner\Release"

$UpdaterExePath   = "$UpdaterProj\bin\Release\net10.0\win-x64\publish\updater_helper.exe"
$LauncherExePath  = "$LauncherProj\bin\Release\net10.0\win-x64\publish\launcher.exe"

$TestInstall      = "C:\temp\myapp_test_install"
$BaselineSnapshot = "C:\temp\baseline_v1"          # frozen copy of v1, never overwritten
$UpdateZip        = "C:\temp\update_v2.zip"

$AppDataUpdateDir = "$env:APPDATA\com.example\myapp\Update"
$SkipMarkerGlob   = "$env:APPDATA\com.example\myapp\skipped_*"
$UpdaterLog       = "$env:LOCALAPPDATA\MyApp\updater.log"
# -----------------------------------------------------------------------------------

function Build-DotnetProjects {
    Write-Host "==> Publishing updater_helper..." -ForegroundColor Cyan
    Push-Location $UpdaterProj
    dotnet publish -c Release -r win-x64
    Pop-Location

    Write-Host "==> Publishing launcher..." -ForegroundColor Cyan
    Push-Location $LauncherProj
    dotnet publish -c Release -r win-x64
    Pop-Location
}

function Build-FlutterApp {
    Write-Host "==> Building Flutter Windows release..." -ForegroundColor Cyan
    Push-Location $ProjectRoot
    flutter build windows --release
    Pop-Location
}

function Copy-UpdaterIntoRelease {
    New-Item -ItemType Directory -Path "$ReleaseDir\Updater" -Force | Out-Null
    Copy-Item $UpdaterExePath "$ReleaseDir\Updater\" -Force
}

function Install-FromFolder($sourceAppFolder) {
    Remove-Item $TestInstall -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path "$TestInstall\app-1.0.0" -Force | Out-Null
    New-Item -ItemType Directory -Path "$TestInstall\Updater" -Force | Out-Null
    Copy-Item "$sourceAppFolder\*" "$TestInstall\app-1.0.0\" -Recurse -Force
    Copy-Item "$sourceAppFolder\Updater\updater_helper.exe" "$TestInstall\Updater\" -Force
    Copy-Item $LauncherExePath "$TestInstall\" -Force
    Set-Content -Path "$TestInstall\current.json" -Value '{"current_version":"app-1.0.0"}'
}

switch ($Mode) {

    "Baseline" {
        Build-DotnetProjects
        Build-FlutterApp
        Copy-UpdaterIntoRelease

        Write-Host "==> Freezing v1 snapshot to $BaselineSnapshot ..." -ForegroundColor Cyan
        Remove-Item $BaselineSnapshot -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Path $BaselineSnapshot -Force | Out-Null
        Copy-Item "$ReleaseDir\*" $BaselineSnapshot -Recurse -Force

        Write-Host "==> Installing v1 into test folder..." -ForegroundColor Cyan
        Install-FromFolder $BaselineSnapshot

        Write-Host ""
        Write-Host "v1 baseline built, frozen, and installed." -ForegroundColor Green
        Write-Host "Run: & '$TestInstall\launcher.exe'"
    }

    "Update" {
        Build-DotnetProjects
        Build-FlutterApp
        Copy-UpdaterIntoRelease

        Write-Host "==> Packaging update zip..." -ForegroundColor Cyan
        Remove-Item $UpdateZip -Force -ErrorAction SilentlyContinue
        Compress-Archive -Path "$ReleaseDir\*" -DestinationPath $UpdateZip -Force

        $hash = (Get-FileHash $UpdateZip -Algorithm SHA256).Hash.ToLower()
        $size = (Get-Item $UpdateZip).Length

        Write-Host ""
        Write-Host "UPDATE ZIP READY: $UpdateZip" -ForegroundColor Green
        Write-Host "checksum_sha256: $hash"
        Write-Host "file_size_bytes: $size ($([math]::Round($size / 1MB, 1)) MB)"
        Write-Host ""
        Write-Host "Next steps:" -ForegroundColor Yellow
        Write-Host "  1. Upload $UpdateZip to Firebase Storage"
        Write-Host "  2. Update the Firestore doc with the checksum_sha256 and file_size_bytes above"
        Write-Host "  3. (optional local test) python -m http.server 8080   -- run this from C:\temp"
        Write-Host "  4. .\build_and_test_update.ps1 -Mode Reset"
        Write-Host "  5. & '$TestInstall\launcher.exe'   -- should detect and pull this update"
    }

    "Reset" {
        if (-not (Test-Path $BaselineSnapshot)) {
            Write-Host "No baseline snapshot found at $BaselineSnapshot." -ForegroundColor Red
            Write-Host "Run '.\build_and_test_update.ps1 -Mode Baseline' at least once first."
            exit 1
        }

        Write-Host "==> Resetting test installation to frozen v1 snapshot..." -ForegroundColor Cyan
        Stop-Process -Name "myapp" -Force -ErrorAction SilentlyContinue
        Stop-Process -Name "launcher" -Force -ErrorAction SilentlyContinue
        Stop-Process -Name "updater_helper" -Force -ErrorAction SilentlyContinue

        Remove-Item $AppDataUpdateDir -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item $UpdaterLog -Force -ErrorAction SilentlyContinue
        Get-ChildItem $SkipMarkerGlob -ErrorAction SilentlyContinue | Remove-Item -Force

        Install-FromFolder $BaselineSnapshot

        Write-Host ""
        Write-Host "Done! Reset to v1 from the frozen snapshot (not the live build folder)." -ForegroundColor Green
        Write-Host "Run: & '$TestInstall\launcher.exe'"
    }
}
