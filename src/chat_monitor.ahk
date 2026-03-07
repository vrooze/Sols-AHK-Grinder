; ==============================================================================
; Chat/OCR Runtime Module
; ==============================================================================

StartDrawChatBox(*) {
    UpdateLiveStatus("Draw ChatBox: Click & drag to define region")
    ChatMonitor.DrawingMode := true
    
    ; Draw a live selection rectangle while dragging.
    KeyWait("LButton", "D")  ; Wait for button down
    MouseGetPos(&x1, &y1)
    overlay := CreateSelectionOverlay()
    while GetKeyState("LButton", "P") {
        MouseGetPos(&x2, &y2)
        UpdateSelectionOverlay(overlay, x1, y1, x2, y2)
        Sleep(10)
    }
    MouseGetPos(&x2, &y2)
    DestroySelectionOverlay(overlay)
    
    ; Normalize coordinates
    ChatMonitor.ChatBoxX1 := Min(x1, x2)
    ChatMonitor.ChatBoxY1 := Min(y1, y2)
    ChatMonitor.ChatBoxX2 := Max(x1, x2)
    ChatMonitor.ChatBoxY2 := Max(y1, y2)
    
    ChatMonitor.DrawingMode := false
    if (ChatMonitor.ShowBox)
        ShowChatBoxOverlay()
    SaveConfig()
    UpdateLiveStatus("ChatBox Set: " ChatMonitor.ChatBoxX1 "," ChatMonitor.ChatBoxY1 " → " ChatMonitor.ChatBoxX2 "," ChatMonitor.ChatBoxY2)
    SetTimer(() => UpdateLiveStatus(), -2000)
}

FireChatTrigger(trigger, matchedText := "") {
    global ChatMonitor, Toggles
    if !IsObject(trigger)
        return

    now := A_TickCount

    ; Hard merchant cooldown gate (independent from dismiss/ignore).
    if (trigger.action = "merchant_timer"
        && ChatMonitor.LastMerchantTriggerTick > 0
        && now - ChatMonitor.LastMerchantTriggerTick < ChatMonitor.MerchantCooldownMs) {
        return
    }

    ; Merchant timer should not retrigger while an active timer is visible.
    if (trigger.action = "merchant_timer" && ChatMonitor.MerchantAlertEndTick > A_TickCount)
        return

    if (trigger.action != "merchant_timer"
        && now - ChatMonitor.LastTriggerTick < ChatMonitor.AlertCooldownMs
        && ChatMonitor.LastTriggerPhrase = trigger.phrase)
        return

    ChatMonitor.LastTriggerTick := now
    ChatMonitor.LastTriggerPhrase := trigger.phrase
    ChatMonitor.FoundTriggers := [matchedText]

    switch trigger.action {
        case "pause":
            if (!Toggles.Paused) {
                TogglePause()
                UpdateLiveStatus("ChatMonitor paused on '" trigger.phrase "'")
            }
        case "merchant_timer":
            merchantName := trigger.HasOwnProp("merchantName") ? trigger.merchantName : ExtractMerchantName(matchedText)
            merchantColor := trigger.HasOwnProp("merchantColor") ? trigger.merchantColor : MerchantColorForName(merchantName)
            ChatMonitor.LastMerchantTriggerTick := now
            ShowMerchantTimer(150, merchantName, merchantColor)
            UpdateLiveStatus("Merchant detected: 2m30s timer started")
        case "click":
            MsgBox("Chat Trigger: " matchedText, "ChatMonitor Alert", 0x1000)
        case "msgbox":
            MsgBox("Chat Monitor detected: " matchedText, "Alert", 0x1000)
        default:
            MsgBox("Chat Monitor matched: " matchedText, "Alert", 0x1000)
    }
}

ShowMerchantTimer(durationSec := 150, merchantName := "MERCHANT", merchantColor := "FFFFFF") {
    global ChatMonitor

    if !IsObject(ChatMonitor.MerchantAlertGui) {
        g := Gui("+AlwaysOnTop -Caption +ToolWindow", "Merchant Spawn")
        g.BackColor := "101010"
        g.SetFont("s72 Bold", "Segoe UI")
        ChatMonitor.MerchantAlertNameText := g.Add("Text", "x0 y30 w520 Center cFFFFFF BackgroundTrans", "MERCHANT")
        ChatMonitor.MerchantAlertBar := g.Add("Progress", "x65 y192 w390 h34 Range0-100 c5AC8FA Background2A2A2A", 100)
        g.SetFont("s22 Bold", "Segoe UI")
        ; +0x200 vertical-centers text so it sits inside the bar.
        ChatMonitor.MerchantAlertText := g.Add("Text", "x65 y192 w390 h34 +0x200 Center cFFFFFF BackgroundTrans", "2:30")
        g.SetFont("s20", FontName)
        ChatMonitor.MerchantAlertDismissIcon := g.Add("Text", "x245 y238 w30 h30 +Center cFF6666 BackgroundTrans", ICON_TRASH)
        ChatMonitor.MerchantAlertDismissIcon.OnEvent("Click", (*) => HideMerchantTimer())
        ChatMonitor.MerchantAlertGui := g
    }

    nameLen := StrLen(merchantName)
    if (nameLen <= 3)
        nameSize := 84
    else if (nameLen <= 5)
        nameSize := 76
    else if (nameLen <= 7)
        nameSize := 66
    else
        nameSize := 58
    ChatMonitor.MerchantAlertNameText.Move(0, 30, 520, 120)
    ChatMonitor.MerchantAlertNameText.SetFont("s" nameSize " Bold c" merchantColor, "Segoe UI")
    ChatMonitor.MerchantAlertNameText.Value := merchantName
    ChatMonitor.MerchantAlertEndTick := A_TickCount + (durationSec * 1000)
    ChatMonitor.MerchantAlertDurationMs := durationSec * 1000
    ChatMonitor.MerchantAlertText.Value := FormatSecondsCeil(durationSec)
    ChatMonitor.MerchantAlertBar.Value := 100

    x := Max(10, Floor((A_ScreenWidth - 520) / 2))
    y := 34
    ChatMonitor.MerchantAlertGui.Show("x" x " y" y " w520 h282 NoActivate")
    SetTimer(UpdateMerchantTimer, 1000)
    PlayMerchantAlertSound()
}

HideMerchantTimer(*) {
    global ChatMonitor
    EndMerchantTimer()
}

IgnoreMerchantTimer(*) {
    ; Legacy alias kept for compatibility if referenced elsewhere.
    HideMerchantTimer()
}

EndMerchantTimer() {
    global ChatMonitor
    SetTimer(UpdateMerchantTimer, 0)
    ChatMonitor.MerchantAlertEndTick := 0
    ChatMonitor.MerchantAlertDurationMs := 0
    if IsObject(ChatMonitor.MerchantAlertGui)
        ChatMonitor.MerchantAlertGui.Hide()
}

UpdateMerchantTimer() {
    global ChatMonitor
    if !IsObject(ChatMonitor.MerchantAlertGui)
        return
    if (ChatMonitor.MerchantAlertEndTick <= 0) {
        EndMerchantTimer()
        return
    }

    remainingMs := ChatMonitor.MerchantAlertEndTick - A_TickCount
    if (remainingMs <= 0) {
        ChatMonitor.MerchantAlertText.Value := "0:00"
        SoundBeep(500, 140)
        EndMerchantTimer()
        return
    }

    remainingSec := Ceil(remainingMs / 1000)
    ChatMonitor.MerchantAlertText.Value := FormatSecondsCeil(remainingSec)
    if (ChatMonitor.MerchantAlertDurationMs > 0) {
        pct := Round((remainingMs / ChatMonitor.MerchantAlertDurationMs) * 100)
        ChatMonitor.MerchantAlertBar.Value := Max(0, Min(100, pct))
    }
}

FormatSecondsCeil(totalSec) {
    mm := Floor(totalSec / 60)
    ss := Mod(totalSec, 60)
    return mm ":" Format("{:02}", ss)
}

ExtractMerchantName(text) {
    spawn := ParseMerchantSpawn(text)
    if IsObject(spawn)
        return spawn.name
    guessed := GuessMerchantFromText(text)
    if (guessed != "")
        return guessed
    return "MERCHANT"
}

GuessMerchantFromText(text) {
    t := StrUpper(text)
    ; direct matches
    if InStr(t, "MARI")
        return "MARI"
    if InStr(t, "RIN")
        return "RIN"
    if InStr(t, "JESTER")
        return "JESTER"
    ; fuzzy OCR variants
    if RegExMatch(t, "JEST[EAO0DPRF]?")
        return "JESTER"
    if RegExMatch(t, "MAR[1IL]|\bMAR\b")
        return "MARI"
    if RegExMatch(t, "\bR[1I]N\b")
        return "RIN"
    return ""
}

ParseMerchantSpawn(text) {
    cleaned := RegExReplace(text, "\s+", " ")
    ; Supports optional token wrappers, e.g. [Merchant]: >Mari< has arrived
    pattern := "i)\[\s*merchant\s*\]\s*:\s*[\<\[\(\{>]?\s*([A-Za-z][A-Za-z'-]{1,20})\s*[\>\]\)\}<]?\s+has\s+arrived(?:\s+on\s+the\s+island)?"
    if !RegExMatch(cleaned, pattern, &m)
        return 0

    rawName := StrUpper(Trim(m[1]))
    return {
        raw: rawName,
        name: NormalizeMerchantName(rawName, cleaned),
        match: m[0]
    }
}

GetRecentOCRText(text, maxLines := 6) {
    normalized := RegExReplace(text, "\r\n?|\n", "`n")
    lines := StrSplit(normalized, "`n")
    recent := []

    ; Collect only non-empty trailing lines (bottom-most chat lines).
    i := lines.Length
    while (i >= 1 && recent.Length < maxLines) {
        ln := Trim(lines[i])
        if (ln != "")
            recent.InsertAt(1, ln)
        i--
    }
    return recent.Length ? (StrJoin(recent, "`n")) : ""
}

StrJoin(arr, delim := "") {
    out := ""
    for idx, val in arr {
        if (idx > 1)
            out .= delim
        out .= val
    }
    return out
}

NormalizeMerchantName(rawName, fullText := "") {
    name := StrUpper(rawName)
    txt := StrUpper(fullText)
    known := ["MARI", "RIN", "JESTER"]

    for _, k in known {
        if (name = k)
            return k
    }

    ; OCR often reads JESTER as JESTED/JESTEP/JESTEF.
    if (InStr(name, "JEST"))
        return "JESTER"
    if (InStr(name, "MAR"))
        return "MARI"
    if (InStr(name, "RIN"))
        return "RIN"

    ; Fallback: if known vendor exists elsewhere in OCR text, use it.
    for _, k in known {
        if InStr(txt, k)
            return k
    }
    return name
}

MerchantColorForName(name) {
    n := StrUpper(Trim(name))
    switch n {
        case "MARI":
            return "FFFFFF"
        case "RIN":
            return "EA7D3D"
        case "JESTER":
            return "8E59E9"
        default:
            return "FFFFFF"
    }
}

PlayMerchantAlertSound() {
    ; Short stepped pattern to grab attention without being too long.
    for tone in [700, 900, 1150, 900] {
        SoundBeep(tone, 120)
        Sleep(35)
    }
}

CaptureAndOCR() {
    global ChatMonitor, OCR_ScriptPath, OCR_OutputPath, OCR_ErrorPath
    
    ; Validate chat box bounds
    if (ChatMonitor.ChatBoxX2 - ChatMonitor.ChatBoxX1 <= 0 || ChatMonitor.ChatBoxY2 - ChatMonitor.ChatBoxY1 <= 0)
        return ""
    
    if !EnsureNativeOCRScript()
        return ""

    try {
        ChatMonitor.LastOCRError := ""
        try FileDelete(OCR_OutputPath)
        try FileDelete(OCR_ErrorPath)

        x1 := ChatMonitor.ChatBoxX1
        y1 := ChatMonitor.ChatBoxY1
        x2 := ChatMonitor.ChatBoxX2
        y2 := ChatMonitor.ChatBoxY2

        cmd := 'powershell -NoProfile -ExecutionPolicy Bypass -File "' OCR_ScriptPath '"'
            . ' -X1 ' x1 ' -Y1 ' y1 ' -X2 ' x2 ' -Y2 ' y2
            . ' -OutPath "' OCR_OutputPath '"'
            . ' -ErrPath "' OCR_ErrorPath '"'

        RunWait(cmd, , "Hide")
        if (FileExist(OCR_ErrorPath))
            ChatMonitor.LastOCRError := Trim(FileRead(OCR_ErrorPath, "UTF-8"))
        if !FileExist(OCR_OutputPath)
            return ""

        return Trim(FileRead(OCR_OutputPath, "UTF-8"))
    } catch Error as e {
        return ""
    }
}

ProcessOCRText(text) {
    recentText := GetRecentOCRText(text, ChatMonitor.MerchantFreshLines)
    if (recentText = "")
        return 0

    spawn := ParseMerchantSpawn(recentText)
    if IsObject(spawn) {
        return {
            phrase: spawn.match,
            action: "merchant_timer",
            merchantName: spawn.name,
            merchantColor: MerchantColorForName(spawn.name)
        }
    }

    ; OCR fallback when punctuation is mangled but event text exists.
    if (RegExMatch(recentText, "i)\bmerchant\b") && RegExMatch(recentText, "i)\bhas\s+arrived\b")) {
        fallbackName := ExtractMerchantName(recentText)
        return {
            phrase: "[Merchant]: has arrived",
            action: "merchant_timer",
            merchantName: fallbackName,
            merchantColor: MerchantColorForName(fallbackName)
        }
    }
    return 0
}

ChatMonitorLoop() {
    global ChatMonitor, Toggles, LiveBar
    
    if (!ChatMonitor.Enabled)
        return
    
    if (ChatMonitor.ChatBoxX2 - ChatMonitor.ChatBoxX1 <= 0) {
        if (Toggles.Press || Toggles.Click || Toggles.Craft) {
            UpdateLiveStatus("⚠ ChatBox not drawn - monitor skipped")
        }
        return
    }
    
    ; Capture and analyze chat region
    ocrText := CaptureAndOCR()
    
    if (ocrText = "") {
        return
    }
    
    ; Check for triggers
    trigger := ProcessOCRText(ocrText)
    if IsObject(trigger)
        FireChatTrigger(trigger, ocrText)
    
}

