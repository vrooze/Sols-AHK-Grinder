#Requires AutoHotkey v2.0
#SingleInstance Force

; ==============================================================================
; COMPILATION NOTES (for AHK2Exe)
; ==============================================================================
; To compile with embedded resources, add these meta-directives to the top
; of your script BEFORE the #Requires line:
;
;   ;@Ahk2Exe-AddResource "fa7-s900.otf"
;   ;@Ahk2Exe-AddResource "solsrng.png"
;
; Then compile using Build.ps1 or Build.bat
; Resources will extract once on first run, then reuse cached copies.
; Bump RESOURCE_VERSION in section 1 to force re-extraction.
; ==============================================================================

; ==============================================================================
; 1. SYSTEM INITIALIZATION & WINDOWS 11 PATH FIX
; ==============================================================================
global AssetDir := (EnvGet("LOCALAPPDATA") != "" ? EnvGet("LOCALAPPDATA") : A_AppData) "\SolsMacroAssets"
global RESOURCE_VERSION := "1.0"  ; Change this to force resource re-extraction
global VersionFile := AssetDir "\version.txt"

global LogoFile := AssetDir "\solsrng.png"
global FontFile := AssetDir "\solsfont.otf"
global FontName := "Font Awesome 7 Free Solid" 
global IniPath  := A_ScriptDir "\settings.ini"
global IsLoading := false
if !EnsureAssets()
    ExitApp()

EnsureAssets() {
    global AssetDir, VersionFile, RESOURCE_VERSION, FontFile, LogoFile

    isHealthy(path) {
        return FileExist(path) && FileGetSize(path) > 0
    }

    if !DirExist(AssetDir)
        DirCreate(AssetDir)

    needsExtract := !FileExist(VersionFile) || !isHealthy(FontFile) || !isHealthy(LogoFile)
    if !needsExtract {
        try {
            storedVersion := Trim(FileRead(VersionFile))
        } catch Any {
            storedVersion := ""
        }
        if (storedVersion != RESOURCE_VERSION)
            needsExtract := true
    }
    if !needsExtract
        return true

    extractOk := true

    ; Preferred path: embedded resources in compiled EXE (or loose source files in script mode).
    try FileInstall("fa7-s900.otf", FontFile, 1)
    catch Any
        extractOk := false
    try FileInstall("solsrng.png", LogoFile, 1)
    catch Any
        extractOk := false

    ; Fallback path: loose files next to EXE/script.
    if (!isHealthy(FontFile) && FileExist(A_ScriptDir "\fa7-s900.otf"))
        FileCopy(A_ScriptDir "\fa7-s900.otf", FontFile, 1)
    if (!isHealthy(LogoFile) && FileExist(A_ScriptDir "\solsrng.png"))
        FileCopy(A_ScriptDir "\solsrng.png", LogoFile, 1)

    if (isHealthy(FontFile) && isHealthy(LogoFile)) {
        f := FileOpen(VersionFile, "w")
        f.Write(RESOURCE_VERSION)
        f.Close()
        return true
    }

    msg := "Resource extraction failed.`n`n"
    msg .= "Expected files:`n- " FontFile "`n- " LogoFile "`n`n"
    msg .= "Ship EXE with embedded resources or place fa7-s900.otf/solsrng.png next to the EXE."
    if (!extractOk)
        msg .= "`n(FileInstall failed; fallback copy was attempted.)"
    MsgBox(msg, "Error", 48)
    return false
}

; Load font into system
if FileExist(FontFile) {
    DllCall("AddFontResource", "Str", FontFile)
    SendMessage(0x1D, 0, 0, , "ahk_id 0xFFFF") 
}

; Clean up on exit to keep AppData tidy
OnExit((*) => (
    DllCall("RemoveFontResource", "Str", FontFile), 
    0
))

SetControlDelay(-1)
CoordMode("Mouse", "Screen")
CoordMode("ToolTip", "Screen")

global CurrentProfile := "Default"
global Toggles := {Press: false, Click: false, Craft: false, Markers: true, Paused: false, ShowClick: true, ShowCraft: true}
global GUI_Ctrl := {ClickEye: "", CraftEye: "", ChatEye: ""}
global Stats   := {CraftCount: 0, ClickCount: 0}
global Points  := {Click: [], Craft: []}
global Markers := {Click: [], Craft: []}
global OCR_BoxColor := "00FF66"
global OCR_BoxBorderOpacity := 220
global OCR_BoxFillOpacity := 45
global OCR_ScriptPath := AssetDir "\native_ocr_capture.ps1"
global OCR_OutputPath := AssetDir "\ocr_output.txt"
global OCR_ErrorPath := AssetDir "\ocr_error.txt"
global Data    := {
    PressKey: "e", PressModCtrl: 0, PressModShift: 0, PressModAlt: 0, PressDel: 5000, 
    ClickStepDel: 100, ClickLoopDel: 500, 
    CraftStepDel: 200, CraftLoopDel: 600,
    MoveSpeed: 0, CraftTarget: 0,
    HoldDuration: 80 
}

; ==============================================================================
; CHAT MONITOR ADDON - OCR-BASED TRIGGER DETECTION
; ==============================================================================
global ChatMonitor := {
    Enabled: false,
    ChatBoxX1: 0, ChatBoxY1: 0, ChatBoxX2: 500, ChatBoxY2: 500,
    ScanInterval: 500,  ; milliseconds
    MerchantCooldownMs: 600000, ; 10 minutes between merchant alerts
    MerchantFreshLines: 6, ; only scan recent OCR lines to avoid stale chat triggers
    DrawingMode: false,
    FoundTriggers: [],
    ShowBox: false,
    PreviewOverlay: 0,
    AlertCooldownMs: 15000,
    LastTriggerTick: 0,
    LastTriggerPhrase: "",
    MerchantAlertGui: 0,
    MerchantAlertNameText: 0,
    MerchantAlertEndTick: 0,
    MerchantAlertDurationMs: 0,
    MerchantAlertText: 0,
    MerchantAlertBar: 0,
    MerchantAlertDismissIcon: 0,
    LastMerchantTriggerTick: 0,
    LastOCRError: ""
}

; Icon constants
global ICON_EYE_OPEN := Chr(0xf06e)
global ICON_EYE_CLOSED := Chr(0xf070)
global ICON_GEAR := Chr(0xf013)
global ICON_HELP := Chr(0xf059)
global ICON_POWER := Chr(0xf011)
global ICON_PAUSE := Chr(0xf04c)
global ICON_PLAY := Chr(0xf04b)
global ICON_TRASH := Chr(0xf1f8)


EnsureNativeOCRScript() {
    global OCR_ScriptPath

    ocrLines := [
        "[CmdletBinding()]",
        "param(",
        "    [Parameter(Mandatory=$true)][int]$X1,",
        "    [Parameter(Mandatory=$true)][int]$Y1,",
        "    [Parameter(Mandatory=$true)][int]$X2,",
        "    [Parameter(Mandatory=$true)][int]$Y2,",
        "    [Parameter(Mandatory=$true)][string]$OutPath,",
        "    [Parameter(Mandatory=$true)][string]$ErrPath",
        ")",
        "",
        "$ErrorActionPreference = 'Stop'",
        "",
        "function Await-WinRT($Async, [Type]$ResultType) {",
        "    $method = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {",
        "        $_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 1",
        "    } | Select-Object -First 1",
        "    $task = $method.MakeGenericMethod($ResultType).Invoke($null, @($Async))",
        "    $task.Wait()",
        "    return $task.Result",
        "}",
        "",
        "try {",
        "    Add-Type -AssemblyName System.Drawing | Out-Null",
        "    Add-Type -AssemblyName System.Runtime.WindowsRuntime | Out-Null",
        "    [void][Windows.Storage.StorageFile, Windows, ContentType=WindowsRuntime]",
        "    [void][Windows.Storage.Streams.IRandomAccessStream, Windows, ContentType=WindowsRuntime]",
        "    [void][Windows.Graphics.Imaging.BitmapDecoder, Windows, ContentType=WindowsRuntime]",
        "    [void][Windows.Graphics.Imaging.SoftwareBitmap, Windows, ContentType=WindowsRuntime]",
        "    [void][Windows.Media.Ocr.OcrEngine, Windows, ContentType=WindowsRuntime]",
        "    [void][Windows.Media.Ocr.OcrResult, Windows, ContentType=WindowsRuntime]",
        "",
        "    $left = [Math]::Min($X1, $X2)",
        "    $top = [Math]::Min($Y1, $Y2)",
        "    $width = [Math]::Max(1, [Math]::Abs($X2 - $X1))",
        "    $height = [Math]::Max(1, [Math]::Abs($Y2 - $Y1))",
        "",
        "    $bmp = New-Object System.Drawing.Bitmap($width, $height)",
        "    $gfx = [System.Drawing.Graphics]::FromImage($bmp)",
        "    $gfx.CopyFromScreen($left, $top, 0, 0, $bmp.Size)",
        "",
        "    $tmpPng = Join-Path ([IO.Path]::GetTempPath()) ('ocr_' + [Guid]::NewGuid().ToString() + '.png')",
        "    $bmp.Save($tmpPng, [System.Drawing.Imaging.ImageFormat]::Png)",
        "    $gfx.Dispose()",
        "    $bmp.Dispose()",
        "",
        "    $file = Await-WinRT ([Windows.Storage.StorageFile]::GetFileFromPathAsync($tmpPng)) ([Windows.Storage.StorageFile])",
        "    $stream = Await-WinRT ($file.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])",
        "    $decoder = Await-WinRT ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])",
        "    $softwareBitmap = Await-WinRT ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])",
        "",
        "    $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()",
        "    if ($null -eq $engine) {",
        "        [IO.File]::WriteAllText($OutPath, '', [Text.Encoding]::UTF8)",
        "    } else {",
        "        $ocrResult = Await-WinRT ($engine.RecognizeAsync($softwareBitmap)) ([Windows.Media.Ocr.OcrResult])",
        "        [IO.File]::WriteAllText($OutPath, $ocrResult.Text, [Text.Encoding]::UTF8)",
        "    }",
        "",
        "    if (Test-Path $tmpPng) {",
        "        Remove-Item $tmpPng -Force -ErrorAction SilentlyContinue",
        "    }",
        "    [IO.File]::WriteAllText($ErrPath, '', [Text.Encoding]::UTF8)",
        "} catch {",
        "    [IO.File]::WriteAllText($ErrPath, ($_ | Out-String), [Text.Encoding]::UTF8)",
        "    [IO.File]::WriteAllText($OutPath, '', [Text.Encoding]::UTF8)",
        "}"
    ]
    psCode := ""
    for _, ln in ocrLines
        psCode .= ln "`r`n"

    try {
        f := FileOpen(OCR_ScriptPath, "w", "UTF-8")
        f.Write(psCode)
        f.Close()
        return true
    } catch Any {
        return false
    }
}

CreateSelectionOverlay(color := OCR_BoxColor, thickness := 2, fillOpacity := OCR_BoxFillOpacity, borderOpacity := OCR_BoxBorderOpacity) {
    edges := {}
    fill := Gui("-Caption +AlwaysOnTop +ToolWindow +Owner +E0x20 +E0x80000")
    fill.BackColor := color
    edges.Fill := fill
    try WinSetTransparent(fillOpacity, fill.Hwnd)

    for name in ["Top", "Bottom", "Left", "Right"] {
        g := Gui("-Caption +AlwaysOnTop +ToolWindow +Owner +E0x20 +E0x80000")
        g.BackColor := color
        edges.%name% := g
        try WinSetTransparent(borderOpacity, g.Hwnd)
    }
    edges.Thickness := thickness
    return edges
}

UpdateSelectionOverlay(edges, x1, y1, x2, y2) {
    left := Min(x1, x2)
    top := Min(y1, y2)
    width := Max(1, Abs(x2 - x1))
    height := Max(1, Abs(y2 - y1))
    th := edges.Thickness

    edges.Top.Show("x" left " y" top " w" width " h" th " NoActivate")
    edges.Bottom.Show("x" left " y" (top + height - th) " w" width " h" th " NoActivate")
    edges.Left.Show("x" left " y" top " w" th " h" height " NoActivate")
    edges.Right.Show("x" (left + width - th) " y" top " w" th " h" height " NoActivate")
    fillW := Max(1, width - (th * 2))
    fillH := Max(1, height - (th * 2))
    edges.Fill.Show("x" (left + th) " y" (top + th) " w" fillW " h" fillH " NoActivate")
}

DestroySelectionOverlay(edges) {
    if !IsObject(edges)
        return
    for name in ["Fill", "Top", "Bottom", "Left", "Right"] {
        try edges.%name%.Destroy()
    }
}

ParsePointList(iniData) {
    points := []
    Loop Parse iniData, "|" {
        if (A_LoopField != "") {
            xy := StrSplit(A_LoopField, ",")
            if (xy.Length >= 2)
                points.Push({x:xy[1], y:xy[2]})
        }
    }
    return points
}

ConfirmDialog(title, prompt) {
    ToggleConfig("hide")
    result := MsgBox(prompt, title, "4")
    ToggleConfig("show")
    return (result = "Yes")
}

RecordPoint(type, color) {
    if (Toggles.Paused) 
        return
    MouseGetPos(&mx, &my)
    Points.%type%.Push({x:mx, y:my})
    Markers.%type%.Push(CreateMarker(mx, my, color))
    
    if (type = "Click") {
        ClickCountTxt.Value := "Recorded: " Points.Click.Length
    } else {
        CraftCountTxt.Value := "Points: " Points.Craft.Length
    }
    
    SaveConfig()
    UpdateLiveStatus("RECORDED " (type = "Click" ? "CLICK" : "CRAFT") " POINT")
    SetTimer(() => UpdateLiveStatus(), -1500)
}

GameClick(x, y) {
    global Toggles, Data
    ; Instant Abort Check
    if (!Toggles.Click && !Toggles.Craft) 
        return
    if (Toggles.Paused) 
        return

    SendMode(Data.MoveSpeed = 0 ? "Input" : "Event")
    
    ; The "Anti-Idle" Nudge: Moves mouse to point, then nudges 1px
    MouseMove(x, y, Data.MoveSpeed)
    MouseMove(1, 0, 0, "R") ; Nudge right 1px
    MouseMove(-1, 0, 0, "R") ; Nudge back 1px
    
    Sleep(30)
    Click("Down")
    Sleep(Data.HoldDuration)
    Click("Up")
}

CreateMarker(x, y, color) {
    m := Gui("-Caption +AlwaysOnTop +ToolWindow +Owner +E0x20 +E0x80000")
    m.BackColor := color
    m.Show("x" (x-4) " y" (y-4) " w8 h8 NoActivate")
    WinSetTransparent(254, m.Hwnd)
    return m
}

; ==============================================================================
; 2. UI CONSTRUCTION - CONFIGURATION WINDOW
; ==============================================================================
OptGui := Gui("+AlwaysOnTop -Resize", "Macro Configuration")
OptGui.OnEvent("Close", (*) => OptGui.Hide()) 
OptGui.SetFont("s10 Bold")
OptGui.Add("Text", "x10 y15", "Profile:")

ProfileCombo := OptGui.Add("DropDownList", "x70 y12 w100", ["Default"])
ProfileCombo.OnEvent("Change", ChangeProfile)

OptGui.Add("Button", "x175 y11 w50 h25", "New").OnEvent("Click", NewProfile)
OptGui.Add("Button", "x230 y11 w60 h25", "Clone").OnEvent("Click", CloneProfile)
OptGui.Add("Button", "x295 y11 w45 h25", "Del").OnEvent("Click", DeleteProfile)
OptGui.Add("Text", "x10 y45 w340 h2 +0x10") 

; Section 1: Auto Presser
OptGui.SetFont("s9 Bold")
OptGui.Add("GroupBox", "x10 y55 w340 h75", "1. Auto Presser (F1)")
OptGui.SetFont("s8 w400")
OptGui.Add("Text", "x25 y80", "Key:")
InKey := OptGui.Add("Edit", "x55 y77 w40", Data.PressKey)
InKey.OnEvent("Change", (c,*) => (Data.PressKey := c.Value, SaveConfig()))
OptGui.Add("Text", "x100 y80", "Interval:")
AddTimerRow(OptGui, 77, "PressDel", 155)
PressCtrlChk := OptGui.Add("CheckBox", "x25 y105 w50", "Ctrl")
PressCtrlChk.Value := Data.PressModCtrl
PressCtrlChk.OnEvent("Click", (c,*) => (Data.PressModCtrl := c.Value, SaveConfig()))
PressShiftChk := OptGui.Add("CheckBox", "x80 y105 w55", "Shift")
PressShiftChk.Value := Data.PressModShift
PressShiftChk.OnEvent("Click", (c,*) => (Data.PressModShift := c.Value, SaveConfig()))
PressAltChk := OptGui.Add("CheckBox", "x140 y105 w45", "Alt")
PressAltChk.Value := Data.PressModAlt
PressAltChk.OnEvent("Click", (c,*) => (Data.PressModAlt := c.Value, SaveConfig()))

; Section 2: Auto Clicker
OptGui.SetFont("s9 Bold")
OptGui.Add("GroupBox", "x10 y140 w340 h105", "2. Auto Clicker (F2)")
OptGui.SetFont("s8 w400")
ClickCountTxt := OptGui.Add("Text", "x25 y160 w120", "Recorded: 0")

; Eye and Trashcan Icons
; Eye and Trashcan Icons
OptGui.SetFont("s12", FontName)
; Use GUI_Ctrl instead of Data
GUI_Ctrl.ClickEye := OptGui.Add("Text", "x275 y158 w25 h22 +Center +BackgroundTrans", ICON_EYE_OPEN)
GUI_Ctrl.ClickEye.OnEvent("Click", (*) => ToggleSectionMarkers("Click"))
OptGui.Add("Text", "x310 y158 w25 h22 +Center +BackgroundTrans cRed", ICON_TRASH).OnEvent("Click", (*) => WipeSection("Click"))

OptGui.SetFont("s8 w400", "Segoe UI") ; <--- THE CRITICAL RESET
OptGui.Add("Text", "x25 y188", "Step Delay:")
AddTimerRow(OptGui, 185, "ClickStepDel", 155)
OptGui.Add("Text", "x25 y215", "Loop Delay:")
AddTimerRow(OptGui, 212, "ClickLoopDel", 155)

; Section 3: Potion Crafter
OptGui.SetFont("s9 Bold")
OptGui.Add("GroupBox", "x10 y255 w340 h115", "3. Potion Craft (F3)")
OptGui.SetFont("s8 w400")
OptGui.Add("Text", "x25 y275", "Target (0=Inf):")
TargetIn := OptGui.Add("Edit", "x105 y272 w40", Data.CraftTarget)
TargetIn.OnEvent("Change", (c,*) => (Data.CraftTarget := IsNumber(c.Value) ? Integer(c.Value) : 0, SaveConfig()))
CraftCountTxt := OptGui.Add("Text", "x160 y275 w100", "Points: 0")

; Eye and Trashcan Icons
OptGui.SetFont("s12", FontName)
; Use GUI_Ctrl instead of Data
GUI_Ctrl.CraftEye := OptGui.Add("Text", "x275 y273 w25 h22 +Center +BackgroundTrans", ICON_EYE_OPEN)
GUI_Ctrl.CraftEye.OnEvent("Click", (*) => ToggleSectionMarkers("Craft"))
OptGui.Add("Text", "x310 y273 w25 h22 +Center +BackgroundTrans cRed", ICON_TRASH).OnEvent("Click", (*) => WipeSection("Craft"))

OptGui.SetFont("s8 w400", "Segoe UI")
OptGui.Add("Text", "x25 y303", "Step Delay:")
AddTimerRow(OptGui, 300, "CraftStepDel", 155)
OptGui.Add("Text", "x25 y330", "Loop Delay:")
AddTimerRow(OptGui, 327, "CraftLoopDel", 155)

; Global Click Engine Settings
OptGui.SetFont("s9 Bold")
OptGui.Add("GroupBox", "x10 y380 w340 h85", "Global Click Engine Settings")
OptGui.SetFont("s8 w400")
OptGui.Add("Text", "x25 y405 w130", "Click Hold Duration (ms):")
HoldIn := OptGui.Add("Edit", "x160 y402 w40", Data.HoldDuration)
HoldIn.OnEvent("Change", (c,*) => (Data.HoldDuration := IsNumber(c.Value) ? Integer(c.Value) : 80, SaveConfig()))

OptGui.Add("Text", "x25 y435 w130", "Mouse Move Speed (0-10):")
SpeedSlider := OptGui.Add("Slider", "x160 y430 w160 Range0-10 ToolTip", Data.MoveSpeed)
SpeedSlider.OnEvent("Change", (s,*) => (Data.MoveSpeed := s.Value, SaveConfig()))

OptGui.Add("Button", "x10 y475 w165 h30", "Wipe ALL Profiles").OnEvent("Click", WipeData)
MarkerBtn := OptGui.Add("Button", "x185 y475 w165 h30", "Hide Markers")
MarkerBtn.OnEvent("Click", ToggleMarkers)

; ==============================================================================
; ChatMonitor Quick Test Section
; ==============================================================================
OptGui.SetFont("s9 Bold")
OptGui.Add("GroupBox", "x10 y515 w340 h105", "Chat Monitor (OCR - TESTING)")
OptGui.SetFont("s12", FontName)
GUI_Ctrl.ChatEye := OptGui.Add("Text", "x275 y540 w25 h22 +Center +BackgroundTrans c666666", ICON_EYE_CLOSED)
GUI_Ctrl.ChatEye.OnEvent("Click", (*) => ToggleChatBoxOverlay())
OptGui.Add("Text", "x310 y540 w25 h22 +Center +BackgroundTrans cRed", ICON_TRASH).OnEvent("Click", (*) => ClearChatBox())
OptGui.SetFont("s8 w400", "Segoe UI")
OptGui.Add("Button", "x25 y540 w240 h25", "Draw Chat Box").OnEvent("Click", StartDrawChatBox)

; ==============================================================================
; 3. STATUS WINDOW - CLEANED & STABILIZED
; ==============================================================================
StatGui := Gui("-Caption +AlwaysOnTop +Border", "MacroStatus")
StatGui.BackColor := "1A1A1A"
StatGui.SetFont("s9 Bold", "Segoe UI")

; Status Texts
StatusPress := StatGui.Add("Text", "cRed x10 y10 Background1A1A1A", "PRESSER: OFF")
StatusPress.OnEvent("Click", (*) => TogglePresser())
StatusClick := StatGui.Add("Text", "cRed x10 y32 Background1A1A1A", "CLICKER: OFF")
StatusClick.OnEvent("Click", (*) => ToggleClicker())
StatusCraft := StatGui.Add("Text", "cRed x10 y54 Background1A1A1A", "CRAFT: OFF")
StatusCraft.OnEvent("Click", (*) => ToggleCrafter())
StatusChat := StatGui.Add("Text", "cRed x10 y76 Background1A1A1A", "MERCHANT: OFF")
StatusChat.OnEvent("Click", (*) => ToggleChatMonitor())

; Font Awesome Icons
StatGui.SetFont("s14", FontName) 
StatGui.Add("Text", "cWhite x140 y8 w25 h25 +Center Background1A1A1A", ICON_GEAR).OnEvent("Click", (*) => ToggleConfig())
StatGui.Add("Text", "cWhite x170 y8 w25 h25 +Center Background1A1A1A", ICON_HELP).OnEvent("Click", (*) => ShowHelp())
global PausePlayBtn := StatGui.Add("Text", "cWhite x140 y38 w25 h25 +Center Background1A1A1A", ICON_PAUSE)
PausePlayBtn.OnEvent("Click", (*) => TogglePause())
StatGui.Add("Text", "cRed x170 y38 w25 h25 +Center Background1A1A1A", ICON_POWER).OnEvent("Click", (*) => ExitApp())

; System Status Bar
StatGui.SetFont("s8 w400", "Segoe UI")
LiveBar := StatGui.Add("Text", "cWhite x10 y98 w180 Background1A1A1A", "System Idle")

; The Logo - Minimalist Loading
if FileExist(LogoFile) {
    if (FileGetSize(LogoFile) > 0) {
        loaded := false
        ; Keep logo optional: retry once for first-run extraction timing.
        Loop 2 {
            try {
                LogoPic := StatGui.Add("Picture", "x60 y12 w80 h-1", LogoFile)
                try WinSetTransparent(40, "ahk_id " LogoPic.Hwnd)
                loaded := true
                break
            } catch Any {
                if (A_Index = 1)
                    Sleep(150)
            }
        }
    }
}

StatGui.Show("x" (A_ScreenWidth - 220) " y" 50 " w200 h123 NoActivate")

; ==============================================================================
; 4. CORE ENGINES & HELPERS
; ==============================================================================

; ==============================================================================
; 4.1 UI & HELP DISPLAY
; ==============================================================================
ShowHelp(*) {
    H := Gui("-Caption +AlwaysOnTop +Border", "Macro Instruction Manual")
    H.BackColor := "1E1E1E"
    H.SetFont("s11 Bold cWhite", "Segoe UI")
    H.Add("Text", "x0 y15 w380 Center", "--- CONTROL CENTER HOTKEYS ---")
    
    H.SetFont("s10 Bold cYellow"), H.Add("Text", "x20 y55", "F1:"), H.SetFont("s10 cWhite"), H.Add("Text", "x70 y55", "Toggle Auto Presser")
    H.SetFont("s10 Bold cYellow"), H.Add("Text", "x20 y85", "F2:"), H.SetFont("s10 cWhite"), H.Add("Text", "x70 y85", "Toggle Auto Clicker")
    H.SetFont("s10 Bold cYellow"), H.Add("Text", "x20 y115", "F3:"), H.SetFont("s10 cWhite"), H.Add("Text", "x70 y115", "Toggle Potion Crafter")
    
    H.Add("Text", "x20 y145 w340 h2 +0x10") 
    
    H.SetFont("s10 Bold c00FF00"), H.Add("Text", "x20 y160", "Alt + F2:"), H.SetFont("s10 cWhite"), H.Add("Text", "x90 y160", "Record Clicker Point")
    H.SetFont("s10 Bold c00FF00"), H.Add("Text", "x20 y190", "Alt + F3:"), H.SetFont("s10 cWhite"), H.Add("Text", "x90 y190", "Record Crafting Point")
    
    H.Add("Text", "x20 y220 w340 h2 +0x10") 
    
    ; Added F5 for clarity since it's the new pause
    H.SetFont("s10 Bold cFFA500"), H.Add("Text", "x20 y235", "F5 / Pause:"), H.SetFont("s10 cWhite"), H.Add("Text", "x100 y235", "Pause or Resume")
    H.SetFont("s10 Bold c00FFFF"), H.Add("Text", "x20 y265", "F4 / Gear:"), H.SetFont("s10 cWhite"), H.Add("Text", "x100 y265", "Show/Hide Settings")
    H.SetFont("s10 Bold cFF66CC"), H.Add("Text", "x20 y295", "F6 / Merchant:"), H.SetFont("s10 cWhite"), H.Add("Text", "x125 y295", "Toggle Merchant OCR")
    
    H.SetFont("s10 Bold cWhite"), H.Add("Text", "x20 y325", "Ctrl+Shift+S:"), H.SetFont("s10 cWhite"), H.Add("Text", "x125 y325", "Exit Script Safely")
    
    H.Add("Button", "x130 y355 w120 h35", "Got it!").OnEvent("Click", (*) => H.Destroy())
    H.Show("w380 h410")
}

AddTimerRow(guiObj, y, dataKey, xOffset) {
    global Data, IsLoading
    val := Data.%dataKey%
    
    ; 1. Create the Minutes Box
    m := guiObj.Add("Edit", "x" xOffset " y" y " w30", Floor(val / 60000))
    guiObj.SetFont("s7 w400"), guiObj.Add("Text", "x" xOffset+32 " y" y+5 " w10", "m"), guiObj.SetFont("s8 w400")
    
    ; 2. Create the Seconds Box
    s := guiObj.Add("Edit", "x" xOffset+45 " y" y " w30", Floor(Mod(val, 60000) / 1000))
    guiObj.SetFont("s7 w400"), guiObj.Add("Text", "x" xOffset+77 " y" y+5 " w10", "s"), guiObj.SetFont("s8 w400")
    
    ; 3. Create the Milliseconds Box
    ms := guiObj.Add("Edit", "x" xOffset+90 " y" y " w40", Mod(val, 1000))
    guiObj.SetFont("s7 w400"), guiObj.Add("Text", "x" xOffset+132 " y" y+5 " w15", "ms"), guiObj.SetFont("s8 w400")
    
    ; 4. STORE REFERENCES: Save these control objects into Data so LoadConfig() can find them
    Data.%dataKey%_m  := m
    Data.%dataKey%_s  := s
    Data.%dataKey%_ms := ms
    
    ; 5. The Update Logic
    update(*) {
        ; SHIELD: If LoadConfig is currently changing these values, STOP here.
        ; This prevents the old GUI values from overwriting the new Profile data.
        if (IsLoading)
            return
            
        mv  := IsNumber(m.Value)  ? Integer(m.Value)  : 0
        sv  := IsNumber(s.Value)  ? Integer(s.Value)  : 0
        msv := IsNumber(ms.Value) ? Integer(ms.Value) : 0
        
        ; Combine back into total milliseconds
        Data.%dataKey% := (mv * 60000) + (sv * 1000) + msv
        SaveConfig()
    }

    ; Attach the events
    m.OnEvent("Change", update)
    s.OnEvent("Change", update)
    ms.OnEvent("Change", update)
}

; ==============================================================================
; 4.2 CONFIG & PROFILE MANAGEMENT
; ==============================================================================
LoadInitialProfiles() {
    existing := IniRead(IniPath, "Profiles", "List", "Default")
    ProfileCombo.Delete()
    ProfileCombo.Add(StrSplit(existing, "|"))
    global CurrentProfile := IniRead(IniPath, "Profiles", "Active", "Default")
    try 
        ProfileCombo.Choose(CurrentProfile)
    catch {
        ProfileCombo.Choose(1)
        global CurrentProfile := "Default"
    }
}

ChangeProfile(ctrl, *) {
    global CurrentProfile := ctrl.Text
    IniWrite(CurrentProfile, IniPath, "Profiles", "Active")
    
    ; 1. Kill any active loops so they don't interfere with loading
    SetTimer(LoopPresser, 0)
    SetTimer(LoopClicker, 0)
    SetTimer(LoopCrafter, 0)
    Toggles.Press := Toggles.Click := Toggles.Craft := false
    
    ; 2. Run the load
    LoadConfig()
    
    ; 3. Force a visual sync
    UpdateVisuals()
    UpdateLiveStatus("Profile: " CurrentProfile)
}

NewProfile(*) {
    IB := InputBox("Name:", "New", "w200 h100")
    if (IB.Result = "OK" && IB.Value != "")
        AddProfile(IB.Value)
}

CloneProfile(*) {
    IB := InputBox("Name:", "Clone", "w200 h100")
    if (IB.Result = "OK" && IB.Value != "") {
        AddProfile(IB.Value)
        SaveConfig()
    }
}

AddProfile(name) {
    existing := IniRead(IniPath, "Profiles", "List", "Default")
    if (!RegExMatch(existing, "i)\b" name "\b")) {
        IniWrite(existing "|" name, IniPath, "Profiles", "List")
        ProfileCombo.Add([name])
    }
    ProfileCombo.Choose(name)
    ChangeProfile(ProfileCombo)
}

DeleteProfile(*) {
    if (CurrentProfile = "Default")
        return
    existing := IniRead(IniPath, "Profiles", "List", "Default")
    newList := Trim(RegExReplace(existing, "i)\|?\b" CurrentProfile "\b\|?", "|"), "|")
    IniWrite(newList, IniPath, "Profiles", "List")
    IniDelete(IniPath, CurrentProfile)
    LoadInitialProfiles()
}

SaveConfig() {
    p := CurrentProfile
    
    ; 1. Save standard data, skipping GUI control references
    for k, v in Data.OwnProps() {
        ; Skip keys like PressDel_m, PressDel_s, etc.
        if (SubStr(k, -2) = "_m" || SubStr(k, -2) = "_s" || SubStr(k, -3) = "_ms")
            continue
            
        IniWrite(v, IniPath, p, k)
    }

    ; 2. Save Coordinate Lists
    c1 := "", c2 := ""
    for pt in Points.Click
        c1 .= pt.x "," pt.y "|"
    for pt in Points.Craft
        c2 .= pt.x "," pt.y "|"
        
    IniWrite(Trim(c1, "|"), IniPath, p, "ClickList")
    IniWrite(Trim(c2, "|"), IniPath, p, "CraftList")
    
    ; ChatMonitor config
    IniWrite(ChatMonitor.Enabled ? 1 : 0, IniPath, p, "ChatMonitorEnabled")
    IniWrite(ChatMonitor.ChatBoxX1 "," ChatMonitor.ChatBoxY1 "," ChatMonitor.ChatBoxX2 "," ChatMonitor.ChatBoxY2, IniPath, p, "ChatBoxCoords")
    IniWrite(ChatMonitor.ScanInterval, IniPath, p, "ChatScanInterval")
}

LoadConfig() {
    global IsLoading := true
    p := CurrentProfile
    
    ; 1. Clear existing markers and arrays
    for list in [Markers.Click, Markers.Craft]
        for m in list
            try m.Destroy()
            
    Points.Click := [], Markers.Click := [], Points.Craft := [], Markers.Craft := []
    
    try {
        ; 2. Load standard settings from the Data object
        for k, v in Data.OwnProps() {
            ; Skip GUI references and the List strings
            if (SubStr(k, -2) = "_m" || SubStr(k, -2) = "_s" || SubStr(k, -3) = "_ms" || k = "ClickList" || k = "CraftList")
                continue

            def := (k = "PressKey") ? "e" : 0
            rawVal := IniRead(IniPath, p, k, def)
            
            ; Standard data assignment
            if (k = "PressKey") {
                Data.%k% := rawVal
            } else {
                Data.%k% := IsNumber(rawVal) ? Number(rawVal) : def
            }

            ; --- THE FIX: GUI BOX REFRESH ---
            ; This MUST be its own check at the end of the loop iteration
            if Data.HasOwnProp(k "_m") {
                val := Data.%k%
                Data.%k%_m.Value := Floor(val / 60000)
                Data.%k%_s.Value := Floor(Mod(val, 60000) / 1000)
                Data.%k%_ms.Value := Mod(val, 1000)
            }
        }
        
        ; 3. Update static GUI controls
        try InKey.Value := Data.PressKey
        try PressCtrlChk.Value := Data.PressModCtrl
        try PressShiftChk.Value := Data.PressModShift
        try PressAltChk.Value := Data.PressModAlt
        try SpeedSlider.Value := Data.MoveSpeed
        try TargetIn.Value := Data.CraftTarget
        try HoldIn.Value := Data.HoldDuration
        
        ; 4. Explicitly read the lists from the INI
        clickData := IniRead(IniPath, p, "ClickList", "")
        clickPoints := ParsePointList(clickData)
        for pt in clickPoints {
            Points.Click.Push(pt)
            Markers.Click.Push(CreateMarker(pt.x, pt.y, "Purple"))
        }

        craftData := IniRead(IniPath, p, "CraftList", "")
        craftPoints := ParsePointList(craftData)
        for pt in craftPoints {
            Points.Craft.Push(pt)
            Markers.Craft.Push(CreateMarker(pt.x, pt.y, "Red"))
        }
        
        ; ChatMonitor config loading
        ChatMonitor.Enabled := (IniRead(IniPath, p, "ChatMonitorEnabled", 0) + 0) = 1
        chatBoxCoords := IniRead(IniPath, p, "ChatBoxCoords", "0,0,500,500")
        coordParts := StrSplit(chatBoxCoords, ",")
        if (coordParts.Length >= 4) {
            ChatMonitor.ChatBoxX1 := coordParts[1], ChatMonitor.ChatBoxY1 := coordParts[2]
            ChatMonitor.ChatBoxX2 := coordParts[3], ChatMonitor.ChatBoxY2 := coordParts[4]
        }
        ChatMonitor.ScanInterval := IniRead(IniPath, p, "ChatScanInterval", 500)
        
    } catch Any as e {
        UpdateLiveStatus("Load Error: " e.Message)
    }

    ; Update labels
    try ClickCountTxt.Value := "Recorded: " Points.Click.Length
    try CraftCountTxt.Value := "Points: " Points.Craft.Length
    HideChatBoxOverlay()
    ChatMonitor.ShowBox := false
    UpdateChatEyeIcon()

    IsLoading := false
    UpdateVisuals()
}

; ==============================================================================
; 4.3 POINT & MARKER MANAGEMENT
; ==============================================================================
WipeSection(type) {
    if (!ConfirmDialog("Confirm", "Wipe all " type " points?"))
        return

    for m in Markers.%type%
        try m.Destroy()
        
    Markers.%type% := [], Points.%type% := []
    SaveConfig()
    
    ; This ensures the text on the UI updates to "0" immediately
    ClickCountTxt.Value := "Recorded: " Points.Click.Length
    CraftCountTxt.Value := "Points: " Points.Craft.Length
    
    UpdateLiveStatus(type " points wiped")
    SetTimer(() => UpdateLiveStatus(), -1500)
}

WipeData(*) {
    if (ConfirmDialog("Confirm", "Wipe ALL profiles?")) {
        WipeSection("Click")
        WipeSection("Craft")
    }
}

ToggleMarkers(*) {
    Toggles.Markers := !Toggles.Markers
    MarkerBtn.Text := Toggles.Markers ? "Hide Markers" : "Show Markers"
    for list in [Markers.Click, Markers.Craft] {
        for m in list {
            (Toggles.Markers) ? m.Show("NoActivate") : m.Hide()
        }
    }
}

ToggleSectionMarkers(type) {
    global Toggles, Markers, GUI_Ctrl
    Toggles.Show%type% := !Toggles.Show%type%
    
    ; 1. Show/Hide markers
    for m in Markers.%type% {
        (Toggles.Show%type% && Toggles.Markers) ? m.Show("NoActivate") : m.Hide()
    }
    
    ; 2. Define the State
    targetEye := GUI_Ctrl.%type%Eye
    if IsObject(targetEye) {
        if (Toggles.Show%type%) {
            ; --- VISIBLE STATE ---
            ; Clear the "Hidden color" and go back to default
            ; If it was Blue, it goes back to Blue. If White, back to White.
            targetEye.Opt("-c") 
            targetEye.Value := ICON_EYE_OPEN ; Regular Eye
        } else {
            ; --- HIDDEN STATE ---
            targetEye.Opt("+c666666")      ; Dim Gray (or choose your highlight color)
            targetEye.Value := ICON_EYE_CLOSED ; Slashed Eye
        }
    }
    
    UpdateLiveStatus(type " Markers: " (Toggles.Show%type% ? "Visible" : "Hidden"))
    SetTimer(() => UpdateLiveStatus(), -1500)
}

HasChatBoxRegion() {
    return (Abs(ChatMonitor.ChatBoxX2 - ChatMonitor.ChatBoxX1) > 0 && Abs(ChatMonitor.ChatBoxY2 - ChatMonitor.ChatBoxY1) > 0)
}

UpdateChatEyeIcon() {
    targetEye := GUI_Ctrl.ChatEye
    if !IsObject(targetEye)
        return

    if (ChatMonitor.ShowBox) {
        targetEye.Opt("-c")
        targetEye.Value := ICON_EYE_OPEN
    } else {
        targetEye.Opt("+c666666")
        targetEye.Value := ICON_EYE_CLOSED
    }
}

ShowChatBoxOverlay() {
    if !HasChatBoxRegion()
        return false

    HideChatBoxOverlay()
    ChatMonitor.PreviewOverlay := CreateSelectionOverlay()
    UpdateSelectionOverlay(ChatMonitor.PreviewOverlay, ChatMonitor.ChatBoxX1, ChatMonitor.ChatBoxY1, ChatMonitor.ChatBoxX2, ChatMonitor.ChatBoxY2)
    return true
}

HideChatBoxOverlay() {
    if IsObject(ChatMonitor.PreviewOverlay)
        DestroySelectionOverlay(ChatMonitor.PreviewOverlay)
    ChatMonitor.PreviewOverlay := 0
}

ToggleChatBoxOverlay(*) {
    ChatMonitor.ShowBox := !ChatMonitor.ShowBox
    if (ChatMonitor.ShowBox) {
        if !ShowChatBoxOverlay() {
            ChatMonitor.ShowBox := false
            UpdateLiveStatus("Draw ChatBox first")
            SetTimer(() => UpdateLiveStatus(), -1500)
        } else {
            UpdateLiveStatus("ChatBox Preview: ON")
            SetTimer(() => UpdateLiveStatus(), -1500)
        }
    } else {
        HideChatBoxOverlay()
        UpdateLiveStatus("ChatBox Preview: OFF")
        SetTimer(() => UpdateLiveStatus(), -1500)
    }
    UpdateChatEyeIcon()
}

ClearChatBox(*) {
    if !ConfirmDialog("Confirm", "Clear ChatBox region?")
        return

    HideChatBoxOverlay()
    ChatMonitor.ShowBox := false
    ChatMonitor.ChatBoxX1 := 0, ChatMonitor.ChatBoxY1 := 0, ChatMonitor.ChatBoxX2 := 0, ChatMonitor.ChatBoxY2 := 0
    SaveConfig()
    UpdateChatEyeIcon()
    UpdateLiveStatus("ChatBox Cleared")
    SetTimer(() => UpdateLiveStatus(), -1500)
}

; ==============================================================================
; 4.4 STATUS & DISPLAY FUNCTIONS
; ==============================================================================
UpdateLiveStatus(activeMessage := "") {
    global Toggles, LiveBar
    
    ; 1. PAUSED: This overrides everything else
    if (Toggles.Paused) {
        LiveBar.Value := "|| SYSTEM PAUSED"
        return
    }

    ; 2. ACTIVE: Show the current movement or press
    if (activeMessage != "") {
        LiveBar.Value := ">> " activeMessage
        return
    }

    ; 3. WAITING: If ANY macro is enabled, we are "Waiting", not "Idle"
    if (Toggles.Press || Toggles.Click || Toggles.Craft) {
        LiveBar.Value := "System Active: Waiting..."
    } else {
        ; 4. IDLE: Truly nothing is running
        LiveBar.Value := "System Idle"
    }
}

UpdateVisuals() {
    global Toggles, StatusPress, StatusClick, StatusCraft, StatusChat, ChatMonitor
    
    ; Presser Status
    StatusPress.SetFont(Toggles.Press ? "cGreen" : "cRed")
    StatusPress.Value := "PRESSER: " (Toggles.Press ? "ON" : "OFF")
    
    ; Clicker Status
    StatusClick.SetFont(Toggles.Click ? "cGreen" : "cRed")
    StatusClick.Value := "CLICKER: " (Toggles.Click ? "ON" : "OFF")
    
    ; Craft Status
    StatusCraft.SetFont(Toggles.Craft ? "cGreen" : "cRed")
    StatusCraft.Value := "CRAFT: " (Toggles.Craft ? "ON" : "OFF")

    ; Merchant OCR Status
    StatusChat.SetFont(ChatMonitor.Enabled ? "cGreen" : "cRed")
    StatusChat.Value := "MERCHANT: " (ChatMonitor.Enabled ? "ON" : "OFF")
    
    ; If everything is off and not paused, reset LiveBar
    if (!Toggles.Press && !Toggles.Click && !Toggles.Craft && !Toggles.Paused) {
        LiveBar.Value := "System Idle"
    }
}

; ==============================================================================
; 4.5 TOGGLE & CONTROL FUNCTIONS
; ==============================================================================
ToggleConfig(force := "") {
    if (force = "show")
        OptGui.Show()
    else if (force = "hide")
        OptGui.Hide()
    else
        (WinExist("Macro Configuration") ? OptGui.Hide() : OptGui.Show())
}

TogglePause(*) {
    global Toggles, LiveBar, PausePlayBtn
    Toggles.Paused := !Toggles.Paused
    
    if (Toggles.Paused) {
        PausePlayBtn.SetFont("cYellow")
        PausePlayBtn.Value := ICON_PLAY ; Play icon
        LiveBar.Value := "|| SYSTEM PAUSED"
        ; Force stop all timers immediately
        SetTimer(LoopPresser, 0)
        SetTimer(LoopClicker, 0)
        SetTimer(LoopCrafter, 0)
    } else {
        PausePlayBtn.SetFont("cWhite")
        PausePlayBtn.Value := ICON_PAUSE ; Pause icon
        LiveBar.Value := "Resuming..."

        ; RESTART LOGIC: If the toggle was ON, kickstart the loop
        if (Toggles.Press) 
            SetTimer(LoopPresser, -10)
        if (Toggles.Click) 
            SetTimer(LoopClicker, -10)
        if (Toggles.Craft) 
            SetTimer(LoopCrafter, -10)

        ; Clear "Resuming" status after a second
        SetTimer(() => UpdateLiveStatus(), -1000)
    }
    UpdateVisuals()
}

Toggle(toggleKey, timerFunc, onMessage, pointList := "") {
    global Toggles, Stats, LiveBar, Points
    
    ; Validate point requirements for Click and Craft
    if (pointList != "" && Points.%pointList%.Length = 0) {
        LiveBar.Value := "Error: No Points!"
        return
    }
    
    Toggles.%toggleKey% := !Toggles.%toggleKey%
    UpdateVisuals()
    
    if (Toggles.%toggleKey%) {
        ; Special handling: Reset CraftCount on start
        if (toggleKey = "Craft")
            Stats.CraftCount := 0
        
        UpdateLiveStatus("STARTING " onMessage "...")
        SetTimer(timerFunc, -1)
    } else {
        SetTimer(timerFunc, 0)
        UpdateLiveStatus(onMessage " Stopped")
        SetTimer(() => UpdateLiveStatus(), -1500)
    }
}

TogglePresser(*) => Toggle("Press", LoopPresser, "PRESSER")

ToggleClicker(*) => Toggle("Click", LoopClicker, "CLICKER", "Click")

ToggleCrafter(*) => Toggle("Craft", LoopCrafter, "CRAFTER", "Craft")

ToggleChatMonitor(*) {
    global ChatMonitor
    ChatMonitor.Enabled := !ChatMonitor.Enabled
    SaveConfig()
    UpdateVisuals()
    UpdateLiveStatus("Chat Monitor: " (ChatMonitor.Enabled ? "ON" : "OFF"))
    SetTimer(() => UpdateLiveStatus(), -1500)
}

ToggleChatMonitorHotkey(keyName) {
    ToggleChatMonitor()
    ; Prevent keyboard auto-repeat from flipping state while key is held.
    KeyWait(keyName)
}

BuildPresserSendSpec() {
    global Data

    prefix := ""
    if (Data.PressModCtrl)
        prefix .= "^"
    if (Data.PressModShift)
        prefix .= "+"
    if (Data.PressModAlt)
        prefix .= "!"

    key := Trim(Data.PressKey)
    if (key != "")
        return prefix key

    ; Allow modifiers-only presses when no key is set.
    spec := ""
    if (Data.PressModCtrl)
        spec .= "{Ctrl}"
    if (Data.PressModShift)
        spec .= "{Shift}"
    if (Data.PressModAlt)
        spec .= "{Alt}"
    return spec
}

; ==============================================================================
; 4.6 MAIN LOOP ENGINES
; ==============================================================================

; --- KEY PRESSER (F1) ---
LoopPresser() {
    global Toggles, Data
    if (!Toggles.Press || Toggles.Paused) 
        return

    pressSpec := BuildPresserSendSpec()
    if (pressSpec = "") {
        Toggles.Press := false
        UpdateVisuals()
        UpdateLiveStatus("PRESSER ERROR: Set key or modifier")
        return
    }

    ; 1. ACTION
    UpdateLiveStatus("PRESSING '" pressSpec "'")
    SendEvent(pressSpec)
    
    ; 2. THE FIX: Switch to "Waiting" BEFORE we start the 5-second sleep
    ; We use a tiny sleep (100ms) first so your eyes actually see the "Pressing" message
    Sleep(100) 
    UpdateLiveStatus() 

    ; 3. RESPONSIVE WAIT (The 5-second gap)
    EndWait := A_TickCount + Data.PressDel - 100
    while (A_TickCount < EndWait) {
        if (!Toggles.Press || Toggles.Paused) 
            return
        Sleep(10)
    }

    ; 4. REPEAT
    if (Toggles.Press) {
        SetTimer(LoopPresser, -10)
    }
}


LoopClicker() {
    global Toggles, Points, Data, LiveBar
    
    if (!Toggles.Click || Toggles.Paused) {
        LiveBar.Value := "System Idle"
        return
    }

    for idx, pt in Points.Click {
        ; Check BEFORE every single click
        if (!Toggles.Click) {
            return 
        }

        UpdateLiveStatus("CLICKING: " idx "/" Points.Click.Length)
        GameClick(pt.x, pt.y)
        
        ; Responsive delay (checks for "OFF" every 10ms)
        EndWait := A_TickCount + Data.ClickStepDel
        while (A_TickCount < EndWait) {
            if (!Toggles.Click || Toggles.Paused) {
                return
            }
            Sleep(10)
        }
    }
    
    if (Toggles.Click) {
        UpdateLiveStatus() ; Revert to "System Active: Waiting..."
        SetTimer(LoopClicker, -Max(10, Data.ClickLoopDel))
    }
}

; --- POTION CRAFT (F3) ---
LoopCrafter() {
    global Toggles, Points, Data, Stats
    if (!Toggles.Craft || Toggles.Paused) 
        return

    for idx, pt in Points.Craft {
        if (!Toggles.Craft || Toggles.Paused) 
            return
        
        ; --- UPDATED STATUS: Progress vs Target OR Total Count ---
        if (Data.CraftTarget > 0) {
            UpdateLiveStatus("CRAFTING [" (Stats.CraftCount + 1) "/" Data.CraftTarget "]")
        } else {
            UpdateLiveStatus("CRAFTED: " Stats.CraftCount)
        }
            
        GameClick(pt.x, pt.y)
        
        ; STEP DELAY
        EndWait := A_TickCount + Data.CraftStepDel
        while (A_TickCount < EndWait) {
            if (!Toggles.Craft || Toggles.Paused) 
                return
            Sleep(10)
        }
    }
    
    Stats.CraftCount++
    
    ; CHECK TARGET
    if (Data.CraftTarget > 0 && Stats.CraftCount >= Data.CraftTarget) {
        Toggles.Craft := false
        UpdateVisuals()
        UpdateLiveStatus("TARGET REACHED: " Stats.CraftCount)
        
        ; Audible "Finished" sound (Double Beep)
        SoundBeep(750, 200)
        Sleep(50)
        SoundBeep(900, 300)
        return
    }
    
    ; COOLDOWN
    if (Toggles.Craft) {
        UpdateLiveStatus() 
        SetTimer(LoopCrafter, -Max(10, Data.CraftLoopDel))
    }
}

; ==============================================================================
; 5. EVENT HANDLERS & HOTKEYS
; ==============================================================================

^+s::ExitApp()

; --- AUTO PRESSER (Instant Fire) ---
F1::TogglePresser()

; --- AUTO CLICKER (F2) ---
F2::ToggleClicker()

; --- POTION CRAFT (F3) ---
F3::ToggleCrafter()

; --- RECORDING HOTKEYS ---
!F2::RecordPoint("Click", "Purple")
!F3::RecordPoint("Craft", "Red")



F4::ToggleConfig()
F5::TogglePause()

F6::ToggleChatMonitorHotkey("F6")

; Legacy hotkey kept for compatibility.
F9::ToggleChatMonitorHotkey("F9")

; Debug helper: test trigger logic without OCR/game capture.
F10:: {
    IB := InputBox("Paste or type sample chat text:", "Test OCR Trigger", "w420 h150", "[Merchant]: Mari has arrived")
    if (IB.Result != "OK" || Trim(IB.Value) = "")
        return

    fakeText := Trim(IB.Value)
    trigger := ProcessOCRText(fakeText)
    if IsObject(trigger) {
        FireChatTrigger(trigger, fakeText)
    } else {
        UpdateLiveStatus("Test OCR: no trigger match")
        SetTimer(() => UpdateLiveStatus(), -1500)
    }
}

; Debug helper: capture OCR text from current ChatBox region.
F11:: {
    global ChatMonitor
    txt := CaptureAndOCR()
    if (txt = "") {
        detail := ChatMonitor.LastOCRError != "" ? "`n`nError:`n" ChatMonitor.LastOCRError : ""
        MsgBox("OCR returned no text. Check box area and text contrast." detail, "OCR Debug")
        return
    }
    MsgBox(txt, "OCR Debug Text")
}

F8:: {
    global Toggles
    Toggles.Press := false, Toggles.Click := false, Toggles.Craft := false, Toggles.Paused := false
    SetTimer(LoopClicker, 0), SetTimer(LoopCrafter, 0), SetTimer(LoopPresser, 0)
    UpdateVisuals()
    LiveBar.Value := "KILLED ALL"
    SoundBeep(400, 200)
}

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
SetTimer(ChatMonitorLoop, ChatMonitor.ScanInterval)
