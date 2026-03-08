# Sols AHK Grinder

AutoHotkey v2 macro + OCR merchant monitor for Roblox Sols.

## v1.1.0 highlights

- Persistent OCR worker (`native_ocr_worker.ps1`) generated at runtime for faster/steadier scans.
- Merchant alert improvements:
  - configurable timer via `ChatMonitor.MerchantTimerSec` (default `175` = `2:55`)
  - urgency bar colors: green -> amber (last 60s) -> red (last 30s)
  - stronger duplicate-popup guards.
- OCR debug tooling:
  - `F12`: toggle debug window
  - `Ctrl+F12`: toggle file logging
  - auto-refresh + auto-scroll controls in debug window.
- Build script now preserves runtime `settings.ini` by default (no forced overwrite in `build/`).

## Project layout

- `Vroozes Sols Tools.ahk`: Entrypoint, includes modules, startup wiring.
- `src/bootstrap.ahk`: Initialization, asset extraction, globals, shared helpers.
- `src/ui_layout.ahk`: Config GUI + status GUI layout and control wiring.
- `src/core_runtime.ahk`: Macro loops, profile/config logic, hotkeys, core behavior.
- `src/chat_monitor.ahk`: OCR capture/parsing and merchant alert runtime.
- `Build.ps1` / `Build.bat`: Build scripts for AHK2Exe.

## Run (script mode)

1. Install AutoHotkey v2.
2. Launch `Vroozes Sols Tools.ahk`.

## Build EXE

1. Ensure these files exist in project root:
   - `assets/fa7-s900.otf`
   - `assets/solsrng.png`
   - `assets/solsrng.ico`
2. Run:
   - `Build.bat`
   - or `.\Build.ps1`

Output:
- `build/Vroozes Sols Tools.exe`

Optional:
- `build/settings.example.ini` (only when building with `-IncludeExampleIni`)

## Runtime assets

On first run, assets are extracted to:
- `%LOCALAPPDATA%\SolsMacroAssets`

Fallback:
- If embedded extraction fails, the app tries to copy `assets/fa7-s900.otf` / `assets/solsrng.png` from beside the EXE.

## OCR notes

- OCR poll interval default: `500ms`.
- OCR worker/runtime files:
  - `%LOCALAPPDATA%\SolsMacroAssets\native_ocr_worker.ps1`
  - `%LOCALAPPDATA%\SolsMacroAssets\native_ocr_capture.ps1`
  - `%LOCALAPPDATA%\SolsMacroAssets\ocr_output.txt`
  - `%LOCALAPPDATA%\SolsMacroAssets\ocr_error.txt`
  - temp PNG files in `%TEMP%` per OCR pass.
- Debug log file:
  - `A_ScriptDir\ocr_worker_debug.log` (beside EXE/script)

## Git safety snapshots

- Baseline commit: `d814fae`
- Modular refactor commit: `26f519c`

Useful commands:
- `git log --oneline --decorate -n 20`
- `git checkout <commit> -- .`
