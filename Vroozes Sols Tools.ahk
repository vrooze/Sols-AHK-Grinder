;@Ahk2Exe-AddResource assets\fa7-s900.otf
;@Ahk2Exe-AddResource assets\solsrng.png
#Requires AutoHotkey v2.0
#SingleInstance Force

; ==============================================================================
; COMPILATION NOTES (for AHK2Exe)
; ==============================================================================
; To compile with embedded resources, add these meta-directives to the top
; of your script BEFORE the #Requires line:
;
;   ;@Ahk2Exe-AddResource assets\fa7-s900.otf
;   ;@Ahk2Exe-AddResource assets\solsrng.png
;
; Then compile using Build.ps1 or Build.bat
; Resources will extract once on first run, then reuse cached copies.
; Bump RESOURCE_VERSION in section 1 to force re-extraction.
; ==============================================================================

; Modular includes
#Include *i src\bootstrap.ahk
#Include *i src\ui_layout.ahk
#Include *i src\core_runtime.ahk

; ==============================================================================
; 6. CHAT MONITOR ADDON - OCR & TRIGGER DETECTION
; ==============================================================================

; Chat/OCR runtime split for maintainability
#Include *i src\chat_monitor.ahk
; ==============================================================================
; 5. EVENT HANDLERS & HOTKEYS (Revised)
; ==============================================================================

OnMessage(0x0201, (wParam, lParam, msg, hwnd) => (hwnd = StatGui.Hwnd ? PostMessage(0xA1, 2,,, "ahk_id " hwnd) : ""))
LoadInitialProfiles(), LoadConfig()
RestoreReloadState()
ApplyChatMonitorTimer()
