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
    H.SetFont("s10 Bold c8FD3FF"), H.Add("Text", "x20 y355", "Ctrl+Alt+R:"), H.SetFont("s10 cWhite"), H.Add("Text", "x125 y355", "Reload Script")
    
    H.Add("Button", "x130 y390 w120 h35", "Got it!").OnEvent("Click", (*) => H.Destroy())
    H.Show("w380 h445")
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

ProfileSectionName(name) {
    return "profile:" name
}

ConfigSectionName(name) {
    return "config:" name
}

GetIniSectionNames() {
    global IniPath
    sections := []
    seen := Map()
    try iniText := FileRead(IniPath)
    catch Any
        return sections

    iniText := RegExReplace(iniText, "^\x{FEFF}")
    pos := 1
    while RegExMatch(iniText, "m)^\[([^\]\r\n]+)\]\s*$", &m, pos) {
        sectionName := Trim(m[1])
        if (sectionName != "" && !seen.Has(sectionName)) {
            sections.Push(sectionName)
            seen[sectionName] := true
        }
        pos := m.Pos + m.Len
    }
    return sections
}

ListProfileNames() {
    names := []
    for _, sectionName in GetIniSectionNames() {
        if (RegExMatch(sectionName, "i)^profile:(.+)$", &m))
            names.Push(m[1])
    }
    if (names.Length = 0) {
        existing := IniRead(IniPath, "Profiles", "List", "Default")
        for _, legacyName in StrSplit(existing, "|") {
            n := Trim(legacyName)
            if (n != "")
                names.Push(n)
        }
    }
    return names.Length ? names : ["Default"]
}

; ==============================================================================
; 4.2 CONFIG & PROFILE MANAGEMENT
; ==============================================================================
LoadInitialProfiles() {
    existing := ListProfileNames()
    ProfileCombo.Delete()
    ProfileCombo.Add(existing)
    global CurrentProfile := IniRead(IniPath, "Profiles", "Active", "Default")
    found := false
    for _, profileName in existing {
        if (profileName = CurrentProfile) {
            found := true
            break
        }
    }
    if !found
        CurrentProfile := existing[1]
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
    section := ProfileSectionName(name)
    names := ListProfileNames()
    found := false
    for _, existingName in names {
        if (StrLower(existingName) = StrLower(name)) {
            found := true
            break
        }
    }
    if !found {
        IniWrite("", IniPath, section, "PressKey")
        ProfileCombo.Add([name])
    }
    ProfileCombo.Choose(name)
    ChangeProfile(ProfileCombo)
}

DeleteProfile(*) {
    if (CurrentProfile = "Default")
        return
    IniDelete(IniPath, ProfileSectionName(CurrentProfile))
    LoadInitialProfiles()
}

SaveConfig() {
    global NotificationConfig, NotificationTargets
    p := ProfileSectionName(CurrentProfile)
    notifSection := ConfigSectionName("Notifications")
    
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

    ; Shared notification config
    targetList := NotificationConfig.TargetList.Length ? StrJoin(NotificationConfig.TargetList, "|") : ""
    IniWrite(targetList, IniPath, notifSection, "TargetList")
    IniWrite(NotificationConfig.SelectedTarget, IniPath, notifSection, "SelectedTarget")
    IniWrite(NotificationConfig.MerchantEnabled ? 1 : 0, IniPath, notifSection, "WebhookMerchantEnabled")
    IniWrite(NotificationConfig.EggEnabled ? 1 : 0, IniPath, notifSection, "WebhookEggEnabled")
    IniWrite(NotificationConfig.BiomeEnabled ? 1 : 0, IniPath, notifSection, "WebhookBiomeEnabled")
    IniWrite(NotificationConfig.NotifyMari ? 1 : 0, IniPath, notifSection, "WebhookNotifyMari")
    IniWrite(NotificationConfig.NotifyRin ? 1 : 0, IniPath, notifSection, "WebhookNotifyRin")
    IniWrite(NotificationConfig.NotifyJester ? 1 : 0, IniPath, notifSection, "WebhookNotifyJester")

    for _, targetName in NotificationConfig.TargetList {
        if !NotificationTargets.Has(targetName)
            continue
        section := "target:" targetName
        target := NotificationTargets[targetName]
        IniWrite(target.Enabled ? 1 : 0, IniPath, section, "Enabled")
        IniWrite(target.Provider, IniPath, section, "Provider")
        IniWrite(target.Url, IniPath, section, "Url")
        IniWrite(target.Username, IniPath, section, "Username")
        IniWrite(target.Mention, IniPath, section, "Mention")
        IniWrite(target.PushoverToken, IniPath, section, "PushoverToken")
        IniWrite(target.PushoverUserKey, IniPath, section, "PushoverUserKey")
        IniWrite(target.PushoverDevice, IniPath, section, "PushoverDevice")
        IniWrite(target.PushoverPriority, IniPath, section, "PushoverPriority")
        IniWrite(target.PushoverSound, IniPath, section, "PushoverSound")
    }
}

LoadConfig() {
    global NotificationConfig, NotificationTargets
    global IsLoading := true
    p := ProfileSectionName(CurrentProfile)
    notifSection := ConfigSectionName("Notifications")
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
        rawScan := IniRead(IniPath, p, "ChatScanInterval", 1000)
        ChatMonitor.ScanInterval := (IsNumber(rawScan) ? Integer(rawScan) : 1000)
        ChatMonitor.ScanInterval := Max(100, ChatMonitor.ScanInterval)
        ApplyChatMonitorTimer()
        if !ChatMonitor.Enabled
            StopOCRWorker("monitor disabled")
        else
            shouldWarmStartChat := true

        LoadNotificationConfig()
        UpdateNotificationConfigControls()
        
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

DefaultNotificationTarget(targetName := "discord") {
    return {
        Name: targetName,
        Enabled: true,
        Provider: "Discord",
        Url: "",
        Username: "Sols Tools",
        Mention: "",
        PushoverToken: "",
        PushoverUserKey: "",
        PushoverDevice: "",
        PushoverPriority: "0",
        PushoverSound: "bugle"
    }
}

LoadNotificationConfig() {
    global NotificationConfig, NotificationTargets
    notifSection := ConfigSectionName("Notifications")
    NotificationTargets := Map()
    NotificationConfig.TargetList := []
    NotificationConfig.SelectedTarget := IniRead(IniPath, notifSection, "SelectedTarget", "")
    NotificationConfig.MerchantEnabled := (IniRead(IniPath, notifSection, "WebhookMerchantEnabled", 1) + 0) = 1
    NotificationConfig.EggEnabled := (IniRead(IniPath, notifSection, "WebhookEggEnabled", 1) + 0) = 1
    NotificationConfig.BiomeEnabled := (IniRead(IniPath, notifSection, "WebhookBiomeEnabled", 1) + 0) = 1
    NotificationConfig.NotifyMari := (IniRead(IniPath, notifSection, "WebhookNotifyMari", 0) + 0) = 1
    NotificationConfig.NotifyRin := (IniRead(IniPath, notifSection, "WebhookNotifyRin", 1) + 0) = 1
    NotificationConfig.NotifyJester := (IniRead(IniPath, notifSection, "WebhookNotifyJester", 1) + 0) = 1

    targetListRaw := Trim(IniRead(IniPath, notifSection, "TargetList", ""))
    if (targetListRaw = "") {
        legacyUrl := IniRead(IniPath, notifSection, "WebhookUrl", "")
        if (Trim(legacyUrl) != "") {
            target := DefaultNotificationTarget("primary")
            target.Enabled := (IniRead(IniPath, notifSection, "WebhookEnabled", 1) + 0) = 1
            target.Provider := IniRead(IniPath, notifSection, "WebhookProvider", "Discord")
            if !RegExMatch(target.Provider, "i)^(Discord|Pushover|Slack|ntfy|Generic JSON)$")
                target.Provider := "Discord"
            target.Url := legacyUrl
            target.Username := IniRead(IniPath, notifSection, "WebhookUsername", "Sols Tools")
            target.Mention := IniRead(IniPath, notifSection, "WebhookMention", "")
            NotificationTargets[target.Name] := target
            NotificationConfig.TargetList.Push(target.Name)
            if (NotificationConfig.SelectedTarget = "")
                NotificationConfig.SelectedTarget := target.Name
        }
    } else {
        for _, rawName in StrSplit(targetListRaw, "|") {
            targetName := Trim(rawName)
            if (targetName = "")
                continue
            section := "target:" targetName
            target := DefaultNotificationTarget(targetName)
            target.Enabled := (IniRead(IniPath, section, "Enabled", 1) + 0) = 1
            target.Provider := IniRead(IniPath, section, "Provider", "Discord")
            if !RegExMatch(target.Provider, "i)^(Discord|Pushover|Slack|ntfy|Generic JSON)$")
                target.Provider := "Discord"
            target.Url := IniRead(IniPath, section, "Url", "")
            target.Username := IniRead(IniPath, section, "Username", "Sols Tools")
            target.Mention := IniRead(IniPath, section, "Mention", "")
            target.PushoverToken := IniRead(IniPath, section, "PushoverToken", "")
            target.PushoverUserKey := IniRead(IniPath, section, "PushoverUserKey", "")
            target.PushoverDevice := IniRead(IniPath, section, "PushoverDevice", "")
            target.PushoverPriority := IniRead(IniPath, section, "PushoverPriority", "0")
            target.PushoverSound := IniRead(IniPath, section, "PushoverSound", "bugle")
            NotificationTargets[targetName] := target
            NotificationConfig.TargetList.Push(targetName)
        }
    }
    if (NotificationConfig.TargetList.Length = 0) {
        target := DefaultNotificationTarget("primary")
        NotificationTargets[target.Name] := target
        NotificationConfig.TargetList.Push(target.Name)
    }
    if (NotificationConfig.SelectedTarget = "" || !NotificationTargets.Has(NotificationConfig.SelectedTarget))
        NotificationConfig.SelectedTarget := NotificationConfig.TargetList[1]
}

UpdateNotificationConfigControls() {
    global NotificationConfig, NotificationTargets
    currentName := NotificationConfig.SelectedTarget
    current := NotificationTargets.Has(currentName) ? NotificationTargets[currentName] : DefaultNotificationTarget(currentName)

    try {
        NotificationConfig.TargetDrop.Delete()
        NotificationConfig.TargetDrop.Add(NotificationConfig.TargetList)
        NotificationConfig.TargetDrop.Choose(currentName)
    }
    try NotificationConfig.TargetNameEdit.Value := current.Name
    try NotificationConfig.TargetEnabledChk.Value := current.Enabled ? 1 : 0
    try NotificationConfig.ProviderDrop.Choose(current.Provider)
    try NotificationConfig.UrlEdit.Value := current.Url
    try NotificationConfig.UsernameEdit.Value := current.Username
    try NotificationConfig.MentionEdit.Value := current.Mention
    try NotificationConfig.PushoverTokenEdit.Value := current.PushoverToken
    try NotificationConfig.PushoverUserEdit.Value := current.PushoverUserKey
    try NotificationConfig.PushoverDeviceEdit.Value := current.PushoverDevice
    try NotificationConfig.PushoverPriorityDrop.Choose(current.PushoverPriority)
    try NotificationConfig.PushoverSoundEdit.Value := current.PushoverSound
    try NotificationConfig.MerchantChk.Value := NotificationConfig.MerchantEnabled ? 1 : 0
    try NotificationConfig.EggChk.Value := NotificationConfig.EggEnabled ? 1 : 0
    try NotificationConfig.BiomeChk.Value := NotificationConfig.BiomeEnabled ? 1 : 0
    try NotificationConfig.MariChk.Value := NotificationConfig.NotifyMari ? 1 : 0
    try NotificationConfig.RinChk.Value := NotificationConfig.NotifyRin ? 1 : 0
    try NotificationConfig.JesterChk.Value := NotificationConfig.NotifyJester ? 1 : 0
    UpdateNotificationProviderUI(current.Provider)
}

SetGuiControlVisible(ctrl, isVisible) {
    if !IsObject(ctrl)
        return
    try ctrl.Opt(isVisible ? "-Hidden" : "+Hidden")
}

UpdateNotificationProviderUI(providerName := "") {
    global NotificationConfig
    provider := providerName != "" ? providerName : NotificationConfig.ProviderDrop.Text
    usesWebhookFields := (provider = "Discord" || provider = "Slack")
    usesEndpointOnly := (provider = "ntfy" || provider = "Generic JSON")
    usesPushoverFields := provider = "Pushover"
    contentBottom := 136

    SetGuiControlVisible(NotificationConfig.EndpointLabel, usesWebhookFields || usesEndpointOnly)
    SetGuiControlVisible(NotificationConfig.UrlEdit, usesWebhookFields || usesEndpointOnly)
    if (usesWebhookFields || usesEndpointOnly) {
        try NotificationConfig.EndpointLabel.Value := (provider = "ntfy") ? "Topic URL:" : "Endpoint:"
        try NotificationConfig.UrlEdit.Move(18, 164, 392, usesEndpointOnly ? 40 : 52)
        contentBottom := usesEndpointOnly ? 204 : 284
    }

    SetGuiControlVisible(NotificationConfig.UsernameLabel, usesWebhookFields)
    SetGuiControlVisible(NotificationConfig.UsernameEdit, usesWebhookFields)
    SetGuiControlVisible(NotificationConfig.MentionLabel, usesWebhookFields)
    SetGuiControlVisible(NotificationConfig.MentionEdit, usesWebhookFields)

    SetGuiControlVisible(NotificationConfig.PushoverGroup, usesPushoverFields)
    SetGuiControlVisible(NotificationConfig.PushoverTokenLabel, usesPushoverFields)
    SetGuiControlVisible(NotificationConfig.PushoverTokenEdit, usesPushoverFields)
    SetGuiControlVisible(NotificationConfig.PushoverUserLabel, usesPushoverFields)
    SetGuiControlVisible(NotificationConfig.PushoverUserEdit, usesPushoverFields)
    SetGuiControlVisible(NotificationConfig.PushoverDeviceLabel, usesPushoverFields)
    SetGuiControlVisible(NotificationConfig.PushoverDeviceEdit, usesPushoverFields)
    SetGuiControlVisible(NotificationConfig.PushoverPriorityLabel, usesPushoverFields)
    SetGuiControlVisible(NotificationConfig.PushoverPriorityDrop, usesPushoverFields)
    SetGuiControlVisible(NotificationConfig.PushoverSoundLabel, usesPushoverFields)
    SetGuiControlVisible(NotificationConfig.PushoverSoundEdit, usesPushoverFields)
    if usesPushoverFields {
        pushoverY := 144
        try NotificationConfig.PushoverGroup.Move(15, pushoverY, 395, 140)
        try NotificationConfig.PushoverTokenLabel.Move(28, pushoverY + 25, 42, 23)
        try NotificationConfig.PushoverTokenEdit.Move(78, pushoverY + 22, 332, 23)
        try NotificationConfig.PushoverUserLabel.Move(28, pushoverY + 55, 42, 23)
        try NotificationConfig.PushoverUserEdit.Move(78, pushoverY + 52, 332, 23)
        try NotificationConfig.PushoverDeviceLabel.Move(28, pushoverY + 85, 46, 23)
        try NotificationConfig.PushoverDeviceEdit.Move(78, pushoverY + 82, 170, 23)
        try NotificationConfig.PushoverPriorityLabel.Move(265, pushoverY + 85, 42, 23)
        try NotificationConfig.PushoverPriorityDrop.Move(315, pushoverY + 82, 95, 120)
        try NotificationConfig.PushoverSoundLabel.Move(28, pushoverY + 115, 46, 23)
        try NotificationConfig.PushoverSoundEdit.Move(78, pushoverY + 112, 332, 23)
        contentBottom := 284
    } else {
        try NotificationConfig.PushoverGroup.Move(15, 292, 395, 140)
        try NotificationConfig.PushoverTokenLabel.Move(28, 317, 42, 23)
        try NotificationConfig.PushoverTokenEdit.Move(78, 314, 332, 23)
        try NotificationConfig.PushoverUserLabel.Move(28, 347, 42, 23)
        try NotificationConfig.PushoverUserEdit.Move(78, 344, 332, 23)
        try NotificationConfig.PushoverDeviceLabel.Move(28, 377, 46, 23)
        try NotificationConfig.PushoverDeviceEdit.Move(78, 374, 170, 23)
        try NotificationConfig.PushoverPriorityLabel.Move(265, 377, 42, 23)
        try NotificationConfig.PushoverPriorityDrop.Move(315, 374, 95, 120)
        try NotificationConfig.PushoverSoundLabel.Move(28, 407, 46, 23)
        try NotificationConfig.PushoverSoundEdit.Move(78, 404, 332, 23)
    }

    notifyY := contentBottom + 12
    filterY := notifyY + 92
    helpY := filterY + 96
    buttonY := helpY + 60
    winH := buttonY + 80

    try NotificationConfig.NotifyGroup.Move(15, notifyY, 395, 84)
    try NotificationConfig.MerchantChk.Move(30, notifyY + 26, 110, 23)
    try NotificationConfig.EggChk.Move(155, notifyY + 26, 95, 23)
    try NotificationConfig.BiomeChk.Move(270, notifyY + 26, 110, 23)

    try NotificationConfig.MerchantFilterGroup.Move(15, filterY, 395, 86)
    try NotificationConfig.MariChk.Move(30, filterY + 27, 100, 23)
    try NotificationConfig.RinChk.Move(155, filterY + 27, 100, 23)
    try NotificationConfig.JesterChk.Move(280, filterY + 27, 100, 23)

    try NotificationConfig.HelpText.Move(18, helpY, 392, 54)
    try NotificationConfig.TestBtn.Move(18, buttonY, 120, 30)
    try NotificationConfig.CloseBtn.Move(290, buttonY, 120, 30)
    try NotificationConfig.Window.Show("AutoSize")
    try NotificationConfig.Window.Move(,, 430, winH)
}

GetCurrentNotificationTarget() {
    global NotificationConfig, NotificationTargets
    if !NotificationTargets.Has(NotificationConfig.SelectedTarget)
        NotificationTargets[NotificationConfig.SelectedTarget] := DefaultNotificationTarget(NotificationConfig.SelectedTarget)
    return NotificationTargets[NotificationConfig.SelectedTarget]
}

SaveCurrentNotificationTarget() {
    global NotificationConfig, NotificationTargets
    if (NotificationConfig.SelectedTarget = "")
        return
    target := GetCurrentNotificationTarget()
    target.Name := NotificationConfig.SelectedTarget
    try target.Enabled := NotificationConfig.TargetEnabledChk.Value = 1
    try target.Provider := NotificationConfig.ProviderDrop.Text
    try target.Url := Trim(NotificationConfig.UrlEdit.Value)
    try target.Username := Trim(NotificationConfig.UsernameEdit.Value)
    try target.Mention := Trim(NotificationConfig.MentionEdit.Value)
    try target.PushoverToken := Trim(NotificationConfig.PushoverTokenEdit.Value)
    try target.PushoverUserKey := Trim(NotificationConfig.PushoverUserEdit.Value)
    try target.PushoverDevice := Trim(NotificationConfig.PushoverDeviceEdit.Value)
    try target.PushoverPriority := NotificationConfig.PushoverPriorityDrop.Text
    try target.PushoverSound := Trim(NotificationConfig.PushoverSoundEdit.Value)
    NotificationTargets[NotificationConfig.SelectedTarget] := target
}

NotificationTargetChanged(ctrl, *) {
    global NotificationConfig
    SaveCurrentNotificationTarget()
    NotificationConfig.SelectedTarget := ctrl.Text
    UpdateNotificationConfigControls()
    SaveConfig()
}

AddNotificationTarget(*) {
    global NotificationConfig, NotificationTargets
    baseName := "target"
    idx := 1
    while NotificationTargets.Has(baseName idx)
        idx += 1
    newName := baseName idx
    NotificationTargets[newName] := DefaultNotificationTarget(newName)
    NotificationConfig.TargetList.Push(newName)
    NotificationConfig.SelectedTarget := newName
    UpdateNotificationConfigControls()
    SaveConfig()
}

DeleteNotificationTarget(*) {
    global NotificationConfig, NotificationTargets
    if (NotificationConfig.TargetList.Length <= 1)
        return
    targetName := NotificationConfig.SelectedTarget
    if (targetName = "")
        return
    NotificationTargets.Delete(targetName)
    nextList := []
    for _, name in NotificationConfig.TargetList {
        if (name != targetName)
            nextList.Push(name)
    }
    NotificationConfig.TargetList := nextList
    NotificationConfig.SelectedTarget := NotificationConfig.TargetList[1]
    try IniDelete(IniPath, "target:" targetName)
    UpdateNotificationConfigControls()
    SaveConfig()
}

RenameNotificationTarget(ctrl, *) {
    global NotificationConfig, NotificationTargets
    oldName := NotificationConfig.SelectedTarget
    newName := RegExReplace(Trim(ctrl.Value), "[^\w\- ]", "")
    if (newName = "" || newName = oldName)
        return
    if NotificationTargets.Has(newName) {
        ctrl.Value := oldName
        return
    }
    target := GetCurrentNotificationTarget()
    NotificationTargets.Delete(oldName)
    target.Name := newName
    NotificationTargets[newName] := target
    for idx, name in NotificationConfig.TargetList {
        if (name = oldName) {
            NotificationConfig.TargetList[idx] := newName
            break
        }
    }
    try IniDelete(IniPath, "target:" oldName)
    NotificationConfig.SelectedTarget := newName
    UpdateNotificationConfigControls()
    SaveConfig()
}

EnsureWebhookConfigWindow() {
    global NotificationConfig, NotificationProviders
    if IsObject(NotificationConfig.Window)
        return

    g := Gui("+AlwaysOnTop", "Webhook Settings")
    g.OnEvent("Close", (*) => g.Hide())
    g.SetFont("s10 Bold", "Segoe UI")
    g.Add("Text", "x15 y15", "Notification Targets")
    g.SetFont("s8 w400", "Segoe UI")
    g.Add("Text", "x18 y45 w70", "Target:")
    NotificationConfig.TargetDrop := g.Add("DropDownList", "x70 y41 w180", ["primary"])
    NotificationConfig.TargetDrop.OnEvent("Change", NotificationTargetChanged)
    g.Add("Button", "x260 y40 w70 h24", "New").OnEvent("Click", AddNotificationTarget)
    g.Add("Button", "x340 y40 w70 h24", "Delete").OnEvent("Click", DeleteNotificationTarget)

    g.Add("Text", "x18 y77 w70", "Name:")
    NotificationConfig.TargetNameEdit := g.Add("Edit", "x70 y74 w160", "")
    NotificationConfig.TargetNameEdit.OnEvent("LoseFocus", RenameNotificationTarget)
    NotificationConfig.TargetEnabledChk := g.Add("CheckBox", "x250 y76 w120", "Target enabled")
    NotificationConfig.TargetEnabledChk.OnEvent("Click", (c, *) => (SaveCurrentNotificationTarget(), SaveConfig()))

    g.Add("Text", "x18 y110 w70", "Provider:")
    NotificationConfig.ProviderDrop := g.Add("DropDownList", "x90 y106 w210", NotificationProviders)
    NotificationConfig.ProviderDrop.OnEvent("Change", NotificationProviderChanged)

    NotificationConfig.EndpointLabel := g.Add("Text", "x18 y144 w70", "Endpoint:")
    NotificationConfig.UrlEdit := g.Add("Edit", "x18 y164 w392 h52 -Wrap", "")
    NotificationConfig.UrlEdit.OnEvent("Change", (c, *) => (SaveCurrentNotificationTarget(), SaveConfig()))

    NotificationConfig.UsernameLabel := g.Add("Text", "x18 y228 w90", "Display name:")
    NotificationConfig.UsernameEdit := g.Add("Edit", "x110 y225 w300", "")
    NotificationConfig.UsernameEdit.OnEvent("Change", (c, *) => (SaveCurrentNotificationTarget(), SaveConfig()))

    NotificationConfig.MentionLabel := g.Add("Text", "x18 y260 w90", "Ping target:")
    NotificationConfig.MentionEdit := g.Add("Edit", "x110 y257 w300", "")
    NotificationConfig.MentionEdit.OnEvent("Change", (c, *) => (SaveCurrentNotificationTarget(), SaveConfig()))

    NotificationConfig.PushoverGroup := g.Add("GroupBox", "x15 y292 w395 h140", "Pushover")
    NotificationConfig.PushoverTokenLabel := g.Add("Text", "x28 y317 w42", "Token:")
    NotificationConfig.PushoverTokenEdit := g.Add("Edit", "x78 y314 w332", "")
    NotificationConfig.PushoverTokenEdit.OnEvent("Change", (c, *) => (SaveCurrentNotificationTarget(), SaveConfig()))
    NotificationConfig.PushoverUserLabel := g.Add("Text", "x28 y347 w42", "User:")
    NotificationConfig.PushoverUserEdit := g.Add("Edit", "x78 y344 w332", "")
    NotificationConfig.PushoverUserEdit.OnEvent("Change", (c, *) => (SaveCurrentNotificationTarget(), SaveConfig()))
    NotificationConfig.PushoverDeviceLabel := g.Add("Text", "x28 y377 w46", "Device:")
    NotificationConfig.PushoverDeviceEdit := g.Add("Edit", "x78 y374 w170", "")
    NotificationConfig.PushoverDeviceEdit.OnEvent("Change", (c, *) => (SaveCurrentNotificationTarget(), SaveConfig()))
    NotificationConfig.PushoverPriorityLabel := g.Add("Text", "x265 y377 w42", "Priority:")
    NotificationConfig.PushoverPriorityDrop := g.Add("DropDownList", "x315 y374 w95", ["-1","0","1"])
    NotificationConfig.PushoverPriorityDrop.OnEvent("Change", (c, *) => (SaveCurrentNotificationTarget(), SaveConfig()))
    NotificationConfig.PushoverSoundLabel := g.Add("Text", "x28 y407 w46", "Sound:")
    NotificationConfig.PushoverSoundEdit := g.Add("Edit", "x78 y404 w332", "")
    NotificationConfig.PushoverSoundEdit.OnEvent("Change", (c, *) => (SaveCurrentNotificationTarget(), SaveConfig()))

    NotificationConfig.NotifyGroup := g.Add("GroupBox", "x15 y414 w395 h84", "Notify On")
    NotificationConfig.MerchantChk := g.Add("CheckBox", "x30 y440 w110", "Merchant alerts")
    NotificationConfig.MerchantChk.OnEvent("Click", (c, *) => (NotificationConfig.MerchantEnabled := c.Value = 1, SaveConfig()))
    NotificationConfig.EggChk := g.Add("CheckBox", "x155 y440 w95", "Egg alerts")
    NotificationConfig.EggChk.OnEvent("Click", (c, *) => (NotificationConfig.EggEnabled := c.Value = 1, SaveConfig()))
    NotificationConfig.BiomeChk := g.Add("CheckBox", "x270 y440 w110", "Biome alerts")
    NotificationConfig.BiomeChk.OnEvent("Click", (c, *) => (NotificationConfig.BiomeEnabled := c.Value = 1, SaveConfig()))

    NotificationConfig.MerchantFilterGroup := g.Add("GroupBox", "x15 y506 w395 h86", "Merchant Filters")
    NotificationConfig.MariChk := g.Add("CheckBox", "x30 y533 w100", "Mari")
    NotificationConfig.MariChk.OnEvent("Click", (c, *) => (NotificationConfig.NotifyMari := c.Value = 1, SaveConfig()))
    NotificationConfig.RinChk := g.Add("CheckBox", "x155 y533 w100", "Rin")
    NotificationConfig.RinChk.OnEvent("Click", (c, *) => (NotificationConfig.NotifyRin := c.Value = 1, SaveConfig()))
    NotificationConfig.JesterChk := g.Add("CheckBox", "x280 y533 w100", "Jester")
    NotificationConfig.JesterChk.OnEvent("Click", (c, *) => (NotificationConfig.NotifyJester := c.Value = 1, SaveConfig()))

    NotificationConfig.HelpText := g.Add("Text", "x18 y602 w392 h54 c666666", "Discord/Slack support ping targets. ntfy uses the topic URL. Pushover uses app token + user key and is good for reliable phone pushes.")
    NotificationConfig.TestBtn := g.Add("Button", "x18 y662 w120 h30", "Send Test")
    NotificationConfig.TestBtn.OnEvent("Click", TestWebhookNotification)
    NotificationConfig.CloseBtn := g.Add("Button", "x290 y662 w120 h30", "Close")
    NotificationConfig.CloseBtn.OnEvent("Click", (*) => g.Hide())

    NotificationConfig.Window := g
    UpdateNotificationConfigControls()
}

ShowWebhookConfig(*) {
    global NotificationConfig
    EnsureWebhookConfigWindow()
    NotificationConfig.Window.Show("w430 h710")
    UpdateNotificationConfigControls()
}

WebhookJsonEscape(value) {
    s := StrReplace(value, "\", "\\")
    s := StrReplace(s, '"', '\"')
    s := StrReplace(s, "`r", "\r")
    s := StrReplace(s, "`n", "\n")
    s := StrReplace(s, "`t", "\t")
    return s
}

UriEncode(value) {
    out := ""
    text := value ""
    Loop Parse text {
        ch := A_LoopField
        code := Ord(ch)
        if ((code >= 0x30 && code <= 0x39) || (code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A)
            || ch = "-" || ch = "_" || ch = "." || ch = "~") {
            out .= ch
        } else if (ch = " ") {
            out .= "+"
        } else {
            out .= "%" Format("{:02X}", code)
        }
    }
    return out
}

BuildNotificationVisual(eventType, title, message, accentColor := 0) {
    visual := {
        title: title,
        body: message,
        plainText: title "`n" message,
        discordDescription: message,
        discordFieldsJson: "",
        slackBlocksJson: "",
        slackAttachmentsJson: "",
        ntfyTitle: title,
        ntfyBody: title "`n" message,
        ntfyPriority: "",
        ntfyTags: "",
        genericJsonExtra: ""
    }

    if (eventType = "merchant") {
        merchantName := ""
        timerText := ""
        if RegExMatch(message, "i)^([A-Z]+)\s+detected\.\s+Timer started for\s+([0-9:]+)\.", &m) {
            merchantName := StrUpper(m[1])
            timerText := m[2]
        } else if RegExMatch(message, "i)\b(MARI|RIN|JESTER)\b", &m) {
            merchantName := StrUpper(m[1])
        }

        if (merchantName != "") {
            visual.title := "Merchant Spawn: " merchantName
            visual.ntfyTitle := merchantName " Merchant"
            visual.body := (timerText != "") ? "Timer started for " timerText "." : "Merchant detected."
            visual.plainText := merchantName " merchant detected." (timerText != "" ? "`nTimer: " timerText : "")
            visual.discordDescription := "Merchant detected and timer started."
            visual.discordFieldsJson := '[{"name":"Merchant","value":"' WebhookJsonEscape(merchantName) '","inline":true}'
            if (timerText != "")
                visual.discordFieldsJson .= ',{"name":"Timer","value":"' WebhookJsonEscape(timerText) '","inline":true}'
            visual.discordFieldsJson .= "]"
            visual.slackBlocksJson := '[{"type":"header","text":{"type":"plain_text","text":"' WebhookJsonEscape(visual.title) '"}},'
                . '{"type":"section","fields":[{"type":"mrkdwn","text":"*Merchant*`n' WebhookJsonEscape(merchantName) '"}'
            if (timerText != "")
                visual.slackBlocksJson .= ',{"type":"mrkdwn","text":"*Timer*`n' WebhookJsonEscape(timerText) '"}'
            visual.slackBlocksJson .= ']}]'
            visual.ntfyBody := merchantName " merchant detected." (timerText != "" ? "`nTimer: " timerText : "")
            visual.ntfyPriority := "4"
            visual.ntfyTags := "bell,moneybag"
            visual.genericJsonExtra := ',"merchant":"' WebhookJsonEscape(merchantName) '"'
            if (timerText != "")
                visual.genericJsonExtra .= ',"timer":"' WebhookJsonEscape(timerText) '"'
        }
    } else if (eventType = "egg") {
        eggName := ""
        spawnText := ""
        lines := StrSplit(message, "`n")
        if (lines.Length >= 1)
            eggName := Trim(lines[1])
        for _, line in lines {
            if RegExMatch(line, "i)^Spawn Text:\s*(.+)$", &m) {
                spawnText := Trim(m[1])
                break
            }
        }
        if (eggName != "") {
            visual.title := "Egg Spawn: " eggName
            visual.ntfyTitle := eggName
            visual.body := (spawnText != "") ? "Spawn text: " spawnText : "Rare egg detected."
            visual.plainText := eggName (spawnText != "" ? "`nSpawn text: " spawnText : "`nRare egg detected.")
            visual.discordDescription := "Rare egg detected."
            visual.discordFieldsJson := '[{"name":"Aura","value":"' WebhookJsonEscape(eggName) '","inline":true}'
            if (spawnText != "")
                visual.discordFieldsJson .= ',{"name":"Spawn Text","value":"' WebhookJsonEscape(spawnText) '","inline":false}'
            visual.discordFieldsJson .= "]"
            visual.slackBlocksJson := '[{"type":"header","text":{"type":"plain_text","text":"' WebhookJsonEscape(visual.title) '"}},'
                . '{"type":"section","fields":[{"type":"mrkdwn","text":"*Aura*`n' WebhookJsonEscape(eggName) '"}]}'
            if (spawnText != "")
                visual.slackBlocksJson .= ',{"type":"section","text":{"type":"mrkdwn","text":"*Spawn Text*`n' WebhookJsonEscape(spawnText) '"}}'
            visual.slackBlocksJson .= "]"
            visual.ntfyBody := eggName (spawnText != "" ? "`nSpawn text: " spawnText : "")
            visual.ntfyPriority := "4"
            visual.ntfyTags := "bell,star"
            visual.genericJsonExtra := ',"aura":"' WebhookJsonEscape(eggName) '"'
            if (spawnText != "")
                visual.genericJsonExtra .= ',"spawn_text":"' WebhookJsonEscape(spawnText) '"'
        }
    } else if (eventType = "biome") {
        biomeName := ""
        startText := ""
        lines := StrSplit(message, "`n")
        if (lines.Length >= 1)
            biomeName := Trim(lines[1])
        for _, line in lines {
            if RegExMatch(line, "i)^Start Text:\s*(.+)$", &m) {
                startText := Trim(m[1])
                break
            }
        }
        if (biomeName != "") {
            visual.title := "Rare Biome: " biomeName
            visual.ntfyTitle := biomeName " Biome"
            visual.body := (startText != "") ? "Start text: " startText : "Rare biome detected."
            visual.plainText := biomeName (startText != "" ? "`nStart text: " startText : "`nRare biome detected.")
            visual.discordDescription := "Rare biome detected."
            visual.discordFieldsJson := '[{"name":"Biome","value":"' WebhookJsonEscape(biomeName) '","inline":true}'
            if (startText != "")
                visual.discordFieldsJson .= ',{"name":"Start Text","value":"' WebhookJsonEscape(startText) '","inline":false}'
            visual.discordFieldsJson .= "]"
            visual.slackBlocksJson := '[{"type":"header","text":{"type":"plain_text","text":"' WebhookJsonEscape(visual.title) '"}},'
                . '{"type":"section","fields":[{"type":"mrkdwn","text":"*Biome*`n' WebhookJsonEscape(biomeName) '"}]}'
            if (startText != "")
                visual.slackBlocksJson .= ',{"type":"section","text":{"type":"mrkdwn","text":"*Start Text*`n' WebhookJsonEscape(startText) '"}}'
            visual.slackBlocksJson .= "]"
            visual.ntfyBody := biomeName (startText != "" ? "`nStart text: " startText : "")
            visual.ntfyPriority := "4"
            visual.ntfyTags := "bell,cyclone"
            visual.genericJsonExtra := ',"biome":"' WebhookJsonEscape(biomeName) '"'
            if (startText != "")
                visual.genericJsonExtra .= ',"start_text":"' WebhookJsonEscape(startText) '"'
        }
    }

    if (accentColor > 0)
        visual.genericJsonExtra .= ',"color":' accentColor

    return visual
}

SendNotificationToTarget(target, eventType, title, message, accentColor := 0) {
    url := Trim(target.Url)
    provider := target.Provider
    username := Trim(target.Username)
    if (username = "")
        username := "Sols Tools"
    mention := Trim(target.Mention)
    merchantName := ""
    merchantColorInt := 0
    if (eventType = "merchant") {
        if RegExMatch(message, "i)^(MARI|RIN|JESTER)\b", &m)
            merchantName := StrUpper(m[1])
        merchantColorInt := MerchantColorIntForName(merchantName)
    }
    visual := BuildNotificationVisual(eventType, title, message, accentColor > 0 ? accentColor : merchantColorInt)
    payloadText := visual.plainText
    if (mention != "")
        payloadText := mention "`n" payloadText

    try {
        req := ComObject("WinHttp.WinHttpRequest.5.1")
        req.SetTimeouts(5000, 5000, 5000, 5000)

        switch provider {
            case "Discord":
                if (url = "")
                    return false
                req.Open("POST", url, false)
                req.SetRequestHeader("Content-Type", "application/json")
                embedJson := ""
                colorToUse := accentColor > 0 ? accentColor : merchantColorInt
                embedJson := ',"embeds":[{"title":"' WebhookJsonEscape(visual.title) '","description":"' WebhookJsonEscape(visual.discordDescription) '"'
                if (colorToUse > 0)
                    embedJson .= ',"color":' colorToUse
                if (visual.discordFieldsJson != "")
                    embedJson .= ',"fields":' visual.discordFieldsJson
                embedJson .= '}]'
                body := '{"username":"' WebhookJsonEscape(username) '","content":"' WebhookJsonEscape(mention) '"' embedJson '}'
            case "Pushover":
                req.Open("POST", "https://api.pushover.net/1/messages.json", false)
                req.SetRequestHeader("Content-Type", "application/x-www-form-urlencoded")
                body := "token=" UriEncode(target.PushoverToken)
                    . "&user=" UriEncode(target.PushoverUserKey)
                    . "&title=" UriEncode(visual.title)
                    . "&message=" UriEncode(payloadText)
                    . "&priority=" UriEncode(target.PushoverPriority)
                if (Trim(target.PushoverDevice) != "")
                    body .= "&device=" UriEncode(target.PushoverDevice)
                if (Trim(target.PushoverSound) != "")
                    body .= "&sound=" UriEncode(target.PushoverSound)
            case "Slack":
                if (url = "")
                    return false
                req.Open("POST", url, false)
                req.SetRequestHeader("Content-Type", "application/json")
                body := '{"text":"' WebhookJsonEscape((mention != "" ? mention "`n" : "") visual.title) '"'
                if (visual.slackBlocksJson != "")
                    body .= ',"blocks":' visual.slackBlocksJson
                body .= '}'
            case "ntfy":
                if (url = "")
                    return false
                req.Open("POST", url, false)
                req.SetRequestHeader("Title", visual.ntfyTitle)
                req.SetRequestHeader("Content-Type", "text/plain; charset=utf-8")
                req.SetRequestHeader("Markdown", "yes")
                if (visual.ntfyPriority != "")
                    req.SetRequestHeader("Priority", visual.ntfyPriority)
                if (visual.ntfyTags != "")
                    req.SetRequestHeader("Tags", visual.ntfyTags)
                body := (mention != "" ? mention "`n" : "") visual.ntfyBody
            default:
                if (url = "")
                    return false
                req.Open("POST", url, false)
                req.SetRequestHeader("Content-Type", "application/json")
                body := '{"event":"' WebhookJsonEscape(eventType) '","title":"' WebhookJsonEscape(visual.title) '","text":"' WebhookJsonEscape(payloadText) '"' visual.genericJsonExtra '}'
        }

        req.Send(body)
        return true
    } catch Any as e {
        UpdateLiveStatus("Notify failed: " e.Message)
        SetTimer(() => UpdateLiveStatus(), -2500)
        return false
    }
}

NotificationProviderChanged(ctrl, *) {
    SaveCurrentNotificationTarget()
    UpdateNotificationProviderUI(ctrl.Text)
    SaveConfig()
}

SendWebhookNotification(eventType, title, message, accentColor := 0) {
    global NotificationConfig, NotificationTargets
    sentAny := false
    for _, targetName in NotificationConfig.TargetList {
        if !NotificationTargets.Has(targetName)
            continue
        target := NotificationTargets[targetName]
        if !target.Enabled
            continue
        if (target.Provider != "Pushover" && Trim(target.Url) = "")
            continue
        if (target.Provider = "Pushover" && (Trim(target.PushoverToken) = "" || Trim(target.PushoverUserKey) = ""))
            continue
        if SendNotificationToTarget(target, eventType, title, message, accentColor)
            sentAny := true
    }
    return sentAny
}

IsMerchantNotificationEnabled(name) {
    global NotificationConfig
    n := StrUpper(Trim(name))
    switch n {
        case "MARI":
            return NotificationConfig.NotifyMari
        case "RIN":
            return NotificationConfig.NotifyRin
        case "JESTER":
            return NotificationConfig.NotifyJester
        default:
            return true
    }
}

MerchantColorIntForName(name) {
    hex := MerchantColorForName(name)
    if !RegExMatch(hex, "i)^[0-9A-F]{6}$")
        return 0
    return Integer("0x" hex)
}

TestWebhookNotification(*) {
    global CurrentProfile
    SaveCurrentNotificationTarget()
    target := GetCurrentNotificationTarget()
    ok := false
    if target.Enabled
        ok := SendNotificationToTarget(target, "test", "Webhook Test", "Webhook test from profile '" CurrentProfile "'.")
    UpdateLiveStatus(ok ? "Notification test sent" : "Notification test failed")
    SetTimer(() => UpdateLiveStatus(), -2000)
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

ReloadScript(*) {
    SaveReloadState()
    UpdateLiveStatus("Reloading...")
    SetTimer(() => Reload(), -250)
}

SaveReloadState() {
    global ReloadStatePath, Toggles, ChatMonitor
    try {
        IniWrite(Toggles.Press ? 1 : 0, ReloadStatePath, "Runtime", "Press")
        IniWrite(Toggles.Click ? 1 : 0, ReloadStatePath, "Runtime", "Click")
        IniWrite(Toggles.Craft ? 1 : 0, ReloadStatePath, "Runtime", "Craft")
        IniWrite(Toggles.Paused ? 1 : 0, ReloadStatePath, "Runtime", "Paused")
        IniWrite(ChatMonitor.Enabled ? 1 : 0, ReloadStatePath, "Runtime", "ChatMonitorEnabled")
    } catch Any {
    }
}

RestoreReloadState() {
    global ReloadStatePath, Toggles, ChatMonitor, Points, Stats
    if !FileExist(ReloadStatePath)
        return

    try {
        restorePress := (IniRead(ReloadStatePath, "Runtime", "Press", 0) + 0) = 1
        restoreClick := (IniRead(ReloadStatePath, "Runtime", "Click", 0) + 0) = 1
        restoreCraft := (IniRead(ReloadStatePath, "Runtime", "Craft", 0) + 0) = 1
        restorePaused := (IniRead(ReloadStatePath, "Runtime", "Paused", 0) + 0) = 1

        Toggles.Press := restorePress
        Toggles.Click := restoreClick && Points.Click.Length > 0
        Toggles.Craft := restoreCraft && Points.Craft.Length > 0
        Toggles.Paused := restorePaused

        if (Toggles.Press)
            SetTimer(LoopPresser, -1)
        if (Toggles.Click)
            SetTimer(LoopClicker, -1)
        if (Toggles.Craft) {
            Stats.CraftCount := 0
            SetTimer(LoopCrafter, -1)
        }

        UpdateVisuals()
        if (Toggles.Press || Toggles.Click || Toggles.Craft || Toggles.Paused) {
            UpdateLiveStatus("Reload state restored")
            SetTimer(() => UpdateLiveStatus(), -1500)
        }
    } catch Any {
    }

    try FileDelete(ReloadStatePath)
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
    IB := InputBox("Type 'egg', 'biome' or 'merchant' for a quick test, or paste sample chat text:", "Test OCR Trigger", "w420 h150", "egg")
    if (IB.Result != "OK" || Trim(IB.Value) = "")
        return

    fakeText := Trim(IB.Value)
    testMode := StrLower(fakeText)
    if (testMode = "egg") {
        FireChatTrigger({
            phrase: "egg:test",
            action: "egg_alert",
            eggName: "Test Egg Spawn"
        }, "Test Egg Spawn")
        return
    }
    if (testMode = "merchant") {
        FireChatTrigger({
            phrase: "merchant:test",
            action: "merchant_timer",
            merchantName: "TEST",
            merchantColor: "F6D365"
        }, "[Merchant]: TEST has arrived")
        return
    }
    if (testMode = "biome") {
        FireChatTrigger({
            phrase: "biome:test",
            action: "biome_alert",
            biomeName: "DREAMSPACE",
            biomeColor: "D8A8FF",
            biomeStartText: "[Dreamspace]: You begin to feel sleepy..."
        }, "[Dreamspace]: You begin to feel sleepy...")
        return
    }

    triggers := FindOCRTriggers(fakeText)
    if (triggers.Length > 0) {
        for _, trigger in triggers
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
^!r::ReloadScript()

F8:: {
    global Toggles
    Toggles.Press := false, Toggles.Click := false, Toggles.Craft := false, Toggles.Paused := false
    SetTimer(LoopClicker, 0), SetTimer(LoopCrafter, 0), SetTimer(LoopPresser, 0)
    UpdateVisuals()
    LiveBar.Value := "KILLED ALL"
    SoundBeep(400, 200)
}
