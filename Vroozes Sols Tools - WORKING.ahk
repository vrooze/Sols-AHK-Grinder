#Requires AutoHotkey v2.0
#SingleInstance Force

; ==============================================================================
; 1. SYSTEM INITIALIZATION & WINDOWS 11 PATH FIX
; ==============================================================================
global AssetDir := A_AppData "\SolsMacroAssets"
if !DirExist(AssetDir)
    DirCreate(AssetDir)

global LogoFile := AssetDir "\solsrng.png"
global FontFile := AssetDir "\solsfont.otf"
global FontName := "Font Awesome 7 Free Solid" 
global IniPath  := A_ScriptDir "\settings.ini"
global IsLoading := false

; Extracting to AppData avoids Win11 Temp-folder locks
if A_IsCompiled {
    try {
        FileInstall("fa7-s900.otf", FontFile, 1)
        FileInstall("solsrng.png", LogoFile, 1)
    }
} else {
    ; For live script testing
    if !FileExist(FontFile) && FileExist("fa7-s900.otf")
        FileCopy("fa7-s900.otf", FontFile)
    if !FileExist(LogoFile) && FileExist("solsrng.png")
        FileCopy("solsrng.png", LogoFile)
}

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
global GUI_Ctrl := {ClickEye: "", CraftEye: ""}
global Stats   := {CraftCount: 0, ClickCount: 0}
global Points  := {Click: [], Craft: []}
global Markers := {Click: [], Craft: []}
global Data    := {
    PressKey: "e", PressDel: 5000, 
    ClickStepDel: 100, ClickLoopDel: 500, 
    CraftStepDel: 200, CraftLoopDel: 600,
    MoveSpeed: 0, CraftTarget: 0,
    HoldDuration: 80 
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
InKey := OptGui.Add("Edit", "x55 y77 w30", Data.PressKey)
InKey.OnEvent("Change", (c,*) => (Data.PressKey := c.Value, SaveConfig()))
OptGui.Add("Text", "x100 y80", "Interval:")
AddTimerRow(OptGui, 77, "PressDel", 155)

; Section 2: Auto Clicker
OptGui.SetFont("s9 Bold")
OptGui.Add("GroupBox", "x10 y140 w340 h105", "2. Auto Clicker (F2)")
OptGui.SetFont("s8 w400")
ClickCountTxt := OptGui.Add("Text", "x25 y160 w120", "Recorded: 0")

; Eye and Trashcan Icons
; Eye and Trashcan Icons
OptGui.SetFont("s12", FontName)
; Use GUI_Ctrl instead of Data
GUI_Ctrl.ClickEye := OptGui.Add("Text", "x275 y158 w25 h22 +Center +BackgroundTrans", Chr(0xf06e))
GUI_Ctrl.ClickEye.OnEvent("Click", (*) => ToggleSectionMarkers("Click"))
OptGui.Add("Text", "x310 y158 w25 h22 +Center +BackgroundTrans cRed", Chr(0xf1f8)).OnEvent("Click", (*) => WipeSection("Click"))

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
GUI_Ctrl.CraftEye := OptGui.Add("Text", "x275 y273 w25 h22 +Center +BackgroundTrans", Chr(0xf06e))
GUI_Ctrl.CraftEye.OnEvent("Click", (*) => ToggleSectionMarkers("Craft"))
OptGui.Add("Text", "x310 y273 w25 h22 +Center +BackgroundTrans cRed", Chr(0xf1f8)).OnEvent("Click", (*) => WipeSection("Craft"))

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
; 3. STATUS WINDOW - CLEANED & STABILIZED
; ==============================================================================
StatGui := Gui("-Caption +AlwaysOnTop +Border", "MacroStatus")
StatGui.BackColor := "1A1A1A"
StatGui.SetFont("s9 Bold", "Segoe UI")

; Status Texts
StatusPress := StatGui.Add("Text", "cRed x10 y10 w110 Background1A1A1A", "PRESSER: OFF")
StatusPress.OnEvent("Click", (*) => TogglePresser())
StatusClick := StatGui.Add("Text", "cRed x10 y32 w110 Background1A1A1A", "CLICKER: OFF")
StatusClick.OnEvent("Click", (*) => ToggleClicker())
StatusCraft := StatGui.Add("Text", "cRed x10 y54 w110 Background1A1A1A", "CRAFT: OFF")
StatusCraft.OnEvent("Click", (*) => ToggleCrafter())

; Font Awesome Icons
StatGui.SetFont("s14", FontName) 
StatGui.Add("Text", "cWhite x140 y8 w25 h25 +Center Background1A1A1A", Chr(0xf013)).OnEvent("Click", (*) => ToggleConfig())
StatGui.Add("Text", "cWhite x170 y8 w25 h25 +Center Background1A1A1A", Chr(0xf059)).OnEvent("Click", (*) => ShowHelp())
global PausePlayBtn := StatGui.Add("Text", "cWhite x140 y38 w25 h25 +Center Background1A1A1A", Chr(0xf04c))
PausePlayBtn.OnEvent("Click", (*) => TogglePause())
StatGui.Add("Text", "cRed x170 y38 w25 h25 +Center Background1A1A1A", Chr(0xf011)).OnEvent("Click", (*) => ExitApp())

; System Status Bar
StatGui.SetFont("s8 w400", "Segoe UI")
LiveBar := StatGui.Add("Text", "cWhite x10 y80 w180 Background1A1A1A", "System Idle")

; The Logo - Minimalist Loading
if FileExist(LogoFile) {
    ; No extra flags, just standard picture control
    LogoPic := StatGui.Add("Picture", "x60 y12 w80 h-1 +ReadOnly", LogoFile)
    ; Applying transparency to the control via its handle (Standard v2 method)
    try WinSetTransparent(40, "ahk_id " LogoPic.Hwnd)
}

StatGui.Show("x" (A_ScreenWidth - 220) " y" 50 " w200 h105 NoActivate")

; ==============================================================================
; 4. CORE ENGINES & HELPERS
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
    
    H.SetFont("s10 Bold cWhite"), H.Add("Text", "x20 y295", "Ctrl+Shift+S:"), H.SetFont("s10 cWhite"), H.Add("Text", "x125 y295", "Exit Script Safely")
    
    H.Add("Button", "x130 y325 w120 h35", "Got it!").OnEvent("Click", (*) => H.Destroy())
    H.Show("w380 h380")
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

WipeSection(type) {
    if (MsgBox("Wipe all " type " points?", "Confirm", 4) = "No")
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
    if (MsgBox("Wipe ALL profiles?", "Confirm", 4) = "Yes") {
        WipeSection("Click")
        WipeSection("Craft")
    }
}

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
        try SpeedSlider.Value := Data.MoveSpeed
        try TargetIn.Value := Data.CraftTarget
        try HoldIn.Value := Data.HoldDuration
        
        ; 4. Explicitly read the lists from the INI
        clickData := IniRead(IniPath, p, "ClickList", "")
        Loop Parse clickData, "|" {
            if (A_LoopField != "") {
                xy := StrSplit(A_LoopField, ",")
                if (xy.Length >= 2) {
                    Points.Click.Push({x:xy[1], y:xy[2]})
                    Markers.Click.Push(CreateMarker(xy[1], xy[2], "Purple"))
                }
            }
        }

        craftData := IniRead(IniPath, p, "CraftList", "")
        Loop Parse craftData, "|" {
            if (A_LoopField != "") {
                xy := StrSplit(A_LoopField, ",")
                if (xy.Length >= 2) {
                    Points.Craft.Push({x:xy[1], y:xy[2]})
                    Markers.Craft.Push(CreateMarker(xy[1], xy[2], "Red"))
                }
            }
        }
    } catch Any as e {
        UpdateLiveStatus("Load Error: " e.Message)
    }

    ; Update labels
    try ClickCountTxt.Value := "Recorded: " Points.Click.Length
    try CraftCountTxt.Value := "Points: " Points.Craft.Length

    IsLoading := false
    UpdateVisuals()
}

CreateMarker(x, y, color) {
    m := Gui("-Caption +AlwaysOnTop +ToolWindow +Owner +E0x20 +E0x80000")
    m.BackColor := color
    m.Show("x" (x-4) " y" (y-4) " w8 h8 NoActivate")
    WinSetTransparent(254, m.Hwnd)
    return m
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
            targetEye.Value := Chr(0xf06e) ; Regular Eye
        } else {
            ; --- HIDDEN STATE ---
            targetEye.Opt("+c666666")      ; Dim Gray (or choose your highlight color)
            targetEye.Value := Chr(0xf070) ; Slashed Eye
        }
    }
    
    UpdateLiveStatus(type " Markers: " (Toggles.Show%type% ? "Visible" : "Hidden"))
    SetTimer(() => UpdateLiveStatus(), -1500)
}

TogglePause(*) {
    global Toggles, LiveBar, PausePlayBtn
    Toggles.Paused := !Toggles.Paused
    
    if (Toggles.Paused) {
        PausePlayBtn.SetFont("cYellow")
        PausePlayBtn.Value := Chr(0xf04b) ; Play icon
        LiveBar.Value := "|| SYSTEM PAUSED"
        ; Force stop all timers immediately
        SetTimer(LoopPresser, 0)
        SetTimer(LoopClicker, 0)
        SetTimer(LoopCrafter, 0)
    } else {
        PausePlayBtn.SetFont("cWhite")
        PausePlayBtn.Value := Chr(0xf04c) ; Pause icon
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

TogglePresser(*) {
    global Toggles
    Toggles.Press := !Toggles.Press
    UpdateVisuals()
    
    if (Toggles.Press) {
        UpdateLiveStatus("STARTING PRESSER...")
        SetTimer(LoopPresser, -1)
    } else {
        SetTimer(LoopPresser, 0)
        UpdateLiveStatus("Presser Stopped")
        SetTimer(() => UpdateLiveStatus(), -1500)
    }
}

ToggleClicker(*) {
    global Toggles, Points, LiveBar
    if (Points.Click.Length = 0) {
        LiveBar.Value := "Error: No Points!"
        return
    }
    
    Toggles.Click := !Toggles.Click
    UpdateVisuals()
    
    if (Toggles.Click) {
        UpdateLiveStatus("STARTING CLCKER...")
        SetTimer(LoopClicker, -1) 
    } else {
        SetTimer(LoopClicker, 0)
        UpdateLiveStatus("Clicker Stopped")
        SetTimer(() => UpdateLiveStatus(), -1500)
    }
}

ToggleCrafter(*) {
    global Toggles, Points, Stats
    if (Points.Craft.Length = 0) {
        UpdateLiveStatus("Error: No Craft Points!")
        return
    }
    
    Toggles.Craft := !Toggles.Craft
    UpdateVisuals()
    
    if (Toggles.Craft) {
        Stats.CraftCount := 0
        UpdateLiveStatus("STARTING CRAFTER...")
        SetTimer(LoopCrafter, -1)
    } else {
        SetTimer(LoopCrafter, 0)
        UpdateLiveStatus("Crafter Stopped")
        SetTimer(() => UpdateLiveStatus(), -1500)
    }
}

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

; --- KEY PRESSER (F1) ---
LoopPresser() {
    global Toggles, Data
    if (!Toggles.Press || Toggles.Paused) 
        return

    ; 1. ACTION
    UpdateLiveStatus("PRESSING '" Data.PressKey "'")
    SendEvent(Data.PressKey)
    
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
; --- FULLY RESTORED VISUAL UPDATER ---
UpdateVisuals() {
    global Toggles, StatusPress, StatusClick, StatusCraft
    
    ; Presser Status
    StatusPress.SetFont(Toggles.Press ? "cGreen" : "cRed")
    StatusPress.Value := "PRESSER: " (Toggles.Press ? "ON" : "OFF")
    
    ; Clicker Status
    StatusClick.SetFont(Toggles.Click ? "cGreen" : "cRed")
    StatusClick.Value := "CLICKER: " (Toggles.Click ? "ON" : "OFF")
    
    ; Craft Status
    StatusCraft.SetFont(Toggles.Craft ? "cGreen" : "cRed")
    StatusCraft.Value := "CRAFT: " (Toggles.Craft ? "ON" : "OFF")
    
    ; If everything is off and not paused, reset LiveBar
    if (!Toggles.Press && !Toggles.Click && !Toggles.Craft && !Toggles.Paused) {
        LiveBar.Value := "System Idle"
    }
}

ToggleConfig() => (WinExist("Macro Configuration") ? OptGui.Hide() : OptGui.Show())

; ==============================================================================
; 5. FULLY RESTORED ENGINE - RESPONSIVE & VERBOSE
; ==============================================================================

^+s::ExitApp()

; --- AUTO PRESSER (Instant Fire) ---
F1::TogglePresser()

; --- AUTO CLICKER (F2) ---
F2::ToggleClicker()

; --- POTION CRAFT (F3) ---
F3::ToggleCrafter()

; --- RECORDING HOTKEYS ---
!F2:: { ; Alt + F2 to record Clicker Point
    if (Toggles.Paused) 
        return
    MouseGetPos(&mx, &my)
    Points.Click.Push({x:mx, y:my})
    Markers.Click.Push(CreateMarker(mx, my, "Purple"))
    ClickCountTxt.Value := "Recorded: " Points.Click.Length
    SaveConfig()
    UpdateLiveStatus("RECORDED CLICK POINT")
    SetTimer(() => UpdateLiveStatus(), -1500)
}

!F3:: { ; Alt + F3 to record Crafting Point
    if (Toggles.Paused) 
        return
    MouseGetPos(&mx, &my)
    Points.Craft.Push({x:mx, y:my})
    Markers.Craft.Push(CreateMarker(mx, my, "Red"))
    CraftCountTxt.Value := "Points: " Points.Craft.Length
    SaveConfig()
    UpdateLiveStatus("RECORDED CRAFT POINT")
    SetTimer(() => UpdateLiveStatus(), -1500)
}



F4::ToggleConfig()
F5::TogglePause()

F8:: {
    global Toggles
    Toggles.Press := false, Toggles.Click := false, Toggles.Craft := false, Toggles.Paused := false
    SetTimer(LoopClicker, 0), SetTimer(LoopCrafter, 0), SetTimer(LoopPresser, 0)
    UpdateVisuals()
    LiveBar.Value := "KILLED ALL"
    SoundBeep(400, 200)
}

OnMessage(0x0201, (wParam, lParam, msg, hwnd) => (hwnd = StatGui.Hwnd ? PostMessage(0xA1, 2,,, "ahk_id " hwnd) : ""))
LoadInitialProfiles(), LoadConfig()
