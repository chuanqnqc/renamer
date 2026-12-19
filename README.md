# FileRenamer

Desktop batch file renamer with live preview, ordered rename rules, presets, and undo.

Built with Flutter (Windows / macOS / Linux). See [plan.md](plan.md) for the iterative roadmap.

## Run

```bash
flutter pub get
flutter run -d windows
```

## Build the Windows installer

Requirements: Flutter, Visual Studio with the "Desktop development with C++"
workload, and [Inno Setup 7](https://jrsoftware.org/isdl.php).

From PowerShell, in any folder:

```powershell
.\installer\build.ps1
```

The script reads the version from `pubspec.yaml`, deletes the old release
folder, runs `flutter build windows --release`, checks that the release folder
has the app, the Flutter DLLs and the VC++ runtime DLLs, and then compiles
`installer/filerenamer.iss`. The result is
`build\installer\FileRenamer-Setup-<version>.exe`.

If PowerShell blocks the script, run it once with
`powershell -ExecutionPolicy Bypass -File installer\build.ps1`.

The installer installs per user without admin rights, upgrades an older
install in place, and keeps saved presets and undo history (in `%APPDATA%`)
on uninstall.

### Releasing a new version

1. Bump `version:` in `pubspec.yaml`. It is the only place the version is set.
   Never change `AppId` in the `.iss` file.
2. Run `installer\build.ps1`.
3. Install the new exe on a clean Windows user account, test an upgrade over
   the previous version, and test uninstall.

## Iteration status

- [x] Iteration 1 — file intake + identity preview
- [x] Iteration 2 — rule engine
- [x] Iteration 3 — validation + apply
- [x] Iteration 4 — rule list UX
- [x] Iteration 5 — presets
- [x] Iteration 6 — undo
