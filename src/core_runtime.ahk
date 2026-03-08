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
    shouldWarmStartChat := false
    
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
        rawScan := IniRead(IniPath, p, "ChatScanInterval", 500)
        ChatMonitor.ScanInterval := (IsNumber(rawScan) ? Integer(rawScan) : 500)
        ChatMonitor.ScanInterval := Max(100, ChatMonitor.ScanInterval)
        ApplyChatMonitorTimer()
        if !ChatMonitor.Enabled
            StopOCRWorker("monitor disabled")
        else
            shouldWarmStartChat := true
        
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
    if shouldWarmStartChat
        SetTimer(WarmStartChatMonitor, -250)
}

ApplyChatMonitorTimer() {
    global ChatMonitor
    ; Keep one chat monitor timer with a validated interval.
    SetTimer(ChatMonitorLoop, 0)
    SetTimer(ChatMonitorLoop, Max(100, ChatMonitor.ScanInterval))
}

WarmStartChatMonitor() {
    global ChatMonitor
    if !ChatMonitor.Enabled
        return
    ; Ensure periodic scanner timer is always active before one-shot warm scan.
    ApplyChatMonitorTimer()
    ChatMonitor.OCRWorkerPendingId := 0
    ChatMonitor.OCRWorkerReqTick := 0
    EnsureOCRWorkerRunning()
    ChatMonitorLoop()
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
    if !ChatMonitor.Enabled {
        StopOCRWorker("toggle off")
    } else {
        ; Warm worker immediately so first enable does not require a second toggle.
        ApplyChatMonitorTimer()
        WarmStartChatMonitor()
    }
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

F12::ToggleOCRDebugWindow()
^F12::ToggleOCRDebugLogging()

F8:: {
    global Toggles
    Toggles.Press := false, Toggles.Click := false, Toggles.Craft := false, Toggles.Paused := false
    SetTimer(LoopClicker, 0), SetTimer(LoopCrafter, 0), SetTimer(LoopPresser, 0)
    UpdateVisuals()
    LiveBar.Value := "KILLED ALL"
    SoundBeep(400, 200)
}
