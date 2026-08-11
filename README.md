# MyApp — Update Testing Workflow

This documents the update-testing loop for the Windows build: `updater_helper` (.NET, AOT),
`launcher` (.NET, AOT), and the Flutter app itself.

## Folders / projects involved

| Path | What it is |
|---|---|
| `D:\medkart projects\myapp` | Flutter project root (`lib\`, `windows\`, `pubspec.yaml`) |
| `D:\medkart projects\myapp\updater_helper` | .NET project — the process that downloads/applies updates |
| `D:\medkart projects\myapp\launcher` | .NET project — the exe the user actually double-clicks; launches the current app version and hands off to the updater when needed |
| `D:\medkart projects\myapp\build\windows\x64\runner\Release` | Flutter's build output — **gets overwritten every time you run `flutter build windows --release`** |
| `C:\temp\baseline_v1` | A frozen, permanent copy of the v1 build. Never overwritten. This is what "Reset" restores from. |
| `C:\temp\myapp_test_install` | The simulated install folder on your test machine — what `launcher.exe` actually runs from |
| `C:\temp\update_v2.zip` | The packaged update payload you upload to Firebase Storage |

## Running the script

PowerShell needs an explicit path to run a script in the current folder — `build_and_test_update.ps1` alone won't work, it has to be:

```powershell
.\build_and_test_update.ps1 -Mode Baseline
```

If you get a "running scripts is disabled" error, allow it for the current window only:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

## The three modes

### `-Mode Baseline`
**Run this:** once, the very first time, or any time you want to start the test loop over from a clean v1.

**What it does:**
1. `dotnet publish` for `updater_helper` and `launcher`
2. `flutter build windows --release`
3. Copies `updater_helper.exe` into the Release folder's `Updater\` subfolder
4. Copies the whole Release folder into `C:\temp\baseline_v1` (the permanent snapshot)
5. Installs that same build into `C:\temp\myapp_test_install`, writes `current.json` with `"current_version":"app-1.0.0"`

**What changes on disk:** `build\...\Release`, `C:\temp\baseline_v1`, `C:\temp\myapp_test_install`

**After running:** `& 'C:\temp\myapp_test_install\launcher.exe'` should launch v1 normally.

---

### `-Mode Update`
**Run this:** after you've changed code (`lib\main.dart`, other Dart files, `pubspec.yaml`, etc.) and want to produce the next version to test the update mechanism against.

**What it does:**
1. `dotnet publish` for both .NET projects again
2. `flutter build windows --release` again (this **overwrites** `build\...\Release` with your new code — v1 is safe in `baseline_v1`, untouched)
3. Copies `updater_helper.exe` into the Release folder again
4. Zips the Release folder to `C:\temp\update_v2.zip`
5. Prints the SHA-256 checksum and file size of that zip

**What changes on disk:** `build\...\Release` (now contains your new code, not v1), `C:\temp\update_v2.zip`

**What you do manually after:**
1. Upload `update_v2.zip` to Firebase Storage
2. In Firestore, update the update-metadata document with the `checksum_sha256` and `file_size_bytes` values the script printed
3. *(Optional, if testing via local server instead of the real Storage URL)* run `python -m http.server 8080` from `C:\temp`

---

### `-Mode Reset`
**Run this:** right before you want to test that the update actually applies — i.e., after you've done an `Update` run and updated Firestore.

**What it does:**
1. Kills any running `myapp`, `launcher`, `updater_helper` processes
2. Deletes the app's `Update\` staging folder, `updater.log`, and any "skipped update" markers in AppData
3. Wipes `C:\temp\myapp_test_install` and rebuilds it **from the frozen `C:\temp\baseline_v1` snapshot** — not from the live `build\...\Release` folder (which by now holds your new code, not v1)
4. Writes `current.json` back to `"current_version":"app-1.0.0"`

**What changes on disk:** `C:\temp\myapp_test_install` only. `baseline_v1` and `update_v2.zip` are untouched.

**After running:** `& 'C:\temp\myapp_test_install\launcher.exe'` launches v1 again, which should detect and pull the update you just published.

## Typical loop, in order

```powershell
# One-time setup
.\build_and_test_update.ps1 -Mode Baseline

# --- edit lib\main.dart / pubspec.yaml / etc. here ---

.\build_and_test_update.ps1 -Mode Update
# -> upload update_v2.zip to Firebase Storage
# -> paste printed checksum_sha256 / file_size_bytes into Firestore

.\build_and_test_update.ps1 -Mode Reset
& 'C:\temp\myapp_test_install\launcher.exe'
# -> confirm it detects and applies the update

# Repeat from the "edit code" step for the next round of testing


# Lunch the exe directly
& "C:\temp\myapp_test_install\launcher.exe" 


# Get the log of current exe update
Get-Content "$env:LOCALAPPDATA\MyApp\updater.log"
```

## Notes

- `pubspec.yaml`'s version number can stay at `1.0.0` across test rounds — you're only testing the updater mechanism, not doing a real release. Firestore's `checksum_sha256` / `file_size_bytes` are what actually change each round.
- If your app's own update-check logic compares version strings (not just checksums) to decide "is there an update," you'll need a fake version bump somewhere the app reads it from — otherwise it may not think an update exists at all.
- AppData paths (`com.example\myapp`, `MyApp\updater.log`) in the script are guesses based on your original reset script — double check `$AppDataUpdateDir` / `$UpdaterLog` at the top of `build_and_test_update.ps1` if your actual app ID differs.