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
    global ChatMonitor, Toggles, NotificationConfig
    if !IsObject(trigger)
        return

    now := A_TickCount

    if (trigger.action = "merchant_timer")
        ChatMonitor.LastMerchantSeenTick := now
    else if (trigger.action = "egg_alert")
        ChatMonitor.LastEggSeenTick := now
    else if (trigger.action = "biome_alert")
        ChatMonitor.LastBiomeSeenTick := now

    ; Hard merchant cooldown gate (independent from dismiss/ignore).
    if (trigger.action = "merchant_timer"
        && ChatMonitor.LastMerchantTriggerTick > 0
        && now - ChatMonitor.LastMerchantTriggerTick < ChatMonitor.MerchantCooldownMs) {
        return
    }
    ; Extra hard floor to avoid immediate duplicate popup/beeps from OCR jitter.
    if (trigger.action = "merchant_timer"
        && ChatMonitor.LastMerchantHardTriggerTick > 0
        && now - ChatMonitor.LastMerchantHardTriggerTick < ChatMonitor.MerchantRetriggerMinMs) {
        return
    }

    ; Merchant timer should not retrigger while an active timer is visible.
    if (trigger.action = "merchant_timer" && ChatMonitor.MerchantAlertEndTick > A_TickCount)
        return
    if (trigger.action = "merchant_timer"
        && ChatMonitor.LastMerchantDismissUntilTick > now)
        return

    ; Egg alerts should only fire once while the same egg line remains visible in chat.
    if (trigger.action = "egg_alert"
        && ChatMonitor.LastEggVisiblePhrase = trigger.phrase
        && ChatMonitor.LastEggSeenTick > 0
        && now - ChatMonitor.LastEggSeenTick < ChatMonitor.EggResetAfterNoMatchMs)
        return
    if (trigger.action = "egg_alert" && ChatMonitor.EggAlertActive)
        return
    if (trigger.action = "egg_alert"
        && ChatMonitor.LastEggDismissUntilTick > now)
        return
    if (trigger.action = "biome_alert"
        && ChatMonitor.LastBiomeVisiblePhrase = trigger.phrase
        && ChatMonitor.LastBiomeSeenTick > 0
        && now - ChatMonitor.LastBiomeSeenTick < ChatMonitor.BiomeResetAfterNoMatchMs)
        return
    if (trigger.action = "biome_alert" && ChatMonitor.BiomeAlertActive)
        return
    if (trigger.action = "biome_alert"
        && ChatMonitor.LastBiomeDismissUntilTick > now)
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
            if !IsMerchantNotificationEnabled(merchantName) {
                UpdateLiveStatus("Merchant ignored: " merchantName)
                SetTimer(() => UpdateLiveStatus(), -1500)
                return
            }
            timerSec := (ChatMonitor.HasOwnProp("MerchantTimerSec") && IsNumber(ChatMonitor.MerchantTimerSec)) ? Integer(ChatMonitor.MerchantTimerSec) : 175
            timerSec := Max(30, timerSec)
            ChatMonitor.LastMerchantTriggerTick := now
            ChatMonitor.LastMerchantHardTriggerTick := now
            ChatMonitor.LastMerchantVisiblePhrase := trigger.phrase
            ShowMerchantTimer(timerSec, merchantName, merchantColor)
            if (NotificationConfig.MerchantEnabled)
                SendWebhookNotification("merchant", "Merchant Spawn", merchantName " detected. Timer started for " FormatSecondsCeil(timerSec) ".")
            UpdateLiveStatus("Merchant detected: " FormatSecondsCeil(timerSec) " timer started")
        case "egg_alert":
            eggName := trigger.HasOwnProp("eggName") ? trigger.eggName : matchedText
            eggColor := trigger.HasOwnProp("eggColor") ? trigger.eggColor : "F6D365"
            eggSpawnText := trigger.HasOwnProp("eggSpawnText") ? trigger.eggSpawnText : ""
            ChatMonitor.LastEggVisiblePhrase := trigger.phrase
            ChatMonitor.LastEggSeenTick := now
            ShowEggAlert(eggName, eggColor, eggSpawnText)
            if (NotificationConfig.EggEnabled)
                SendWebhookNotification("egg", "Egg Spawned", eggName (eggSpawnText != "" ? "`nSpawn Text: " eggSpawnText : ""), Integer("0x" NormalizeHexColor(eggColor, "F6D365")))
            UpdateLiveStatus("Egg spawned: " eggName)
        case "biome_alert":
            biomeName := trigger.HasOwnProp("biomeName") ? trigger.biomeName : matchedText
            biomeColor := trigger.HasOwnProp("biomeColor") ? trigger.biomeColor : "8FD3FF"
            biomeStartText := trigger.HasOwnProp("biomeStartText") ? trigger.biomeStartText : ""
            ChatMonitor.LastBiomeVisiblePhrase := trigger.phrase
            ChatMonitor.LastBiomeSeenTick := now
            ShowBiomeAlert(biomeName, biomeColor, biomeStartText)
            if (NotificationConfig.BiomeEnabled)
                SendWebhookNotification("biome", "Rare Biome", biomeName (biomeStartText != "" ? "`nStart Text: " biomeStartText : ""), Integer("0x" NormalizeHexColor(biomeColor, "8FD3FF")))
            UpdateLiveStatus("Rare biome: " biomeName)
        case "click":
            MsgBox("Chat Trigger: " matchedText, "ChatMonitor Alert", 0x1000)
        case "msgbox":
            MsgBox("Chat Monitor detected: " matchedText, "Alert", 0x1000)
        default:
            MsgBox("Chat Monitor matched: " matchedText, "Alert", 0x1000)
    }
}

ShowMerchantTimer(durationSec := 175, merchantName := "MERCHANT", merchantColor := "FFFFFF") {
    global ChatMonitor

    if !IsObject(ChatMonitor.MerchantAlertGui) {
        g := Gui("+AlwaysOnTop -Caption +ToolWindow", "Merchant Spawn")
        g.BackColor := "101010"
        g.SetFont("s72 Bold", "Segoe UI")
        ChatMonitor.MerchantAlertNameText := g.Add("Text", "x0 y30 w520 Center cFFFFFF BackgroundTrans", "MERCHANT")
        ChatMonitor.MerchantAlertBar := g.Add("Progress", "x65 y192 w390 h34 Range0-100 c5AC8FA Background2A2A2A", 100)
        g.SetFont("s22 Bold", "Segoe UI")
        ; +0x200 vertical-centers text so it sits inside the bar.
        ChatMonitor.MerchantAlertText := g.Add("Text", "x65 y192 w390 h34 +0x200 Center cFFFFFF BackgroundTrans", FormatSecondsCeil(durationSec))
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
    ChatMonitor.MerchantAlertBarState := ""
    SetMerchantBarVisual(durationSec)
    ChatMonitor.MerchantAlertBar.Value := 100

    x := Max(10, Floor((A_ScreenWidth - 520) / 2))
    y := 34
    ChatMonitor.MerchantAlertGui.Show("x" x " y" y " w520 h282 NoActivate")
    SetTimer(UpdateMerchantTimer, 1000)
    PlayMerchantAlertSound()
}

ShowEggAlert(eggName, eggColor := "F6D365", spawnText := "") {
    global ChatMonitor

    if !IsObject(ChatMonitor.EggAlertGui) {
        g := Gui("+AlwaysOnTop -Caption +ToolWindow", "Egg Spawned")
        g.BackColor := "16120C"
        g.SetFont("s20 Bold", "Segoe UI")
        ChatMonitor.EggAlertTitleText := g.Add("Text", "x0 y18 w500 Center cF6D365 BackgroundTrans", "EGG SPAWNED")
        g.SetFont("s17", "Segoe UI")
        ChatMonitor.EggAlertBodyText := g.Add("Text", "x26 y68 w448 h64 Center cFFFFFF BackgroundTrans", eggName)
        g.SetFont("s20", FontName)
        ChatMonitor.EggAlertDismissIcon := g.Add("Text", "x235 y136 w30 h30 +Center cFF6666 BackgroundTrans", ICON_TRASH)
        ChatMonitor.EggAlertDismissIcon.OnEvent("Click", HideEggAlert)
        ChatMonitor.EggAlertGui := g
    }

    eggText := Trim(eggName)
    if (eggText = "")
        eggText := "Unknown egg"

    subtitle := Trim(spawnText)
    bodyText := (subtitle != "") ? subtitle : eggText

    ChatMonitor.EggAlertTitleText.SetFont("s20 Bold c" NormalizeHexColor(eggColor, "F6D365"), "Segoe UI")
    ChatMonitor.EggAlertTitleText.Value := Trim(eggName)
    ChatMonitor.EggAlertBodyText.Value := bodyText
    ChatMonitor.EggAlertActive := true

    x := Max(10, Floor((A_ScreenWidth - 500) / 2))
    y := 330
    ChatMonitor.EggAlertGui.Show("x" x " y" y " w500 h184 NoActivate")
    PlayEggAlertSound()
    SetTimer(LoopEggAlertSound, ChatMonitor.EggAlarmRepeatMs)
}

ShowBiomeAlert(biomeName, biomeColor := "8FD3FF", startText := "") {
    global ChatMonitor

    if !IsObject(ChatMonitor.BiomeAlertGui) {
        g := Gui("+AlwaysOnTop -Caption +ToolWindow", "Rare Biome")
        g.BackColor := "0E131A"
        g.SetFont("s20 Bold", "Segoe UI")
        ChatMonitor.BiomeAlertTitleText := g.Add("Text", "x0 y18 w500 Center c8FD3FF BackgroundTrans", "RARE BIOME")
        g.SetFont("s17", "Segoe UI")
        ChatMonitor.BiomeAlertBodyText := g.Add("Text", "x26 y68 w448 h64 Center cFFFFFF BackgroundTrans", biomeName)
        g.SetFont("s20", FontName)
        ChatMonitor.BiomeAlertDismissIcon := g.Add("Text", "x235 y136 w30 h30 +Center cFF6666 BackgroundTrans", ICON_TRASH)
        ChatMonitor.BiomeAlertDismissIcon.OnEvent("Click", HideBiomeAlert)
        ChatMonitor.BiomeAlertGui := g
    }

    biomeText := Trim(biomeName)
    if (biomeText = "")
        biomeText := "Unknown biome"

    subtitle := Trim(startText)
    bodyText := (subtitle != "") ? subtitle : biomeText

    ChatMonitor.BiomeAlertTitleText.SetFont("s20 Bold c" NormalizeHexColor(biomeColor, "8FD3FF"), "Segoe UI")
    ChatMonitor.BiomeAlertTitleText.Value := biomeText
    ChatMonitor.BiomeAlertBodyText.Value := bodyText
    ChatMonitor.BiomeAlertActive := true

    x := Max(10, Floor((A_ScreenWidth - 500) / 2))
    y := Min(Max(10, A_ScreenHeight - 224), 540)
    ChatMonitor.BiomeAlertGui.Show("x" x " y" y " w500 h184 NoActivate")
    PlayBiomeAlertSound()
}

HideEggAlert(*) {
    global ChatMonitor
    SetTimer(LoopEggAlertSound, 0)
    if (ChatMonitor.LastEggVisiblePhrase != "") {
        ChatMonitor.LastEggDismissPhrase := ChatMonitor.LastEggVisiblePhrase
        ChatMonitor.LastEggDismissTick := A_TickCount
        ChatMonitor.LastEggDismissUntilTick := A_TickCount + ChatMonitor.EggDismissCooldownMs
    }
    ChatMonitor.EggAlertActive := false
    if IsObject(ChatMonitor.EggAlertGui)
        ChatMonitor.EggAlertGui.Hide()
}

HideBiomeAlert(*) {
    global ChatMonitor
    if (ChatMonitor.LastBiomeVisiblePhrase != "") {
        ChatMonitor.LastBiomeDismissPhrase := ChatMonitor.LastBiomeVisiblePhrase
        ChatMonitor.LastBiomeDismissTick := A_TickCount
        ChatMonitor.LastBiomeDismissUntilTick := A_TickCount + ChatMonitor.BiomeDismissCooldownMs
    }
    ChatMonitor.BiomeAlertActive := false
    if IsObject(ChatMonitor.BiomeAlertGui)
        ChatMonitor.BiomeAlertGui.Hide()
}

LoopEggAlertSound() {
    global ChatMonitor
    if !IsObject(ChatMonitor.EggAlertGui) || !ChatMonitor.EggAlertActive {
        SetTimer(LoopEggAlertSound, 0)
        return
    }
    PlayEggAlertSound()
}

HideMerchantTimer(*) {
    global ChatMonitor
    EndMerchantTimer(true)
}

IgnoreMerchantTimer(*) {
    ; Legacy alias kept for compatibility if referenced elsewhere.
    HideMerchantTimer()
}

EndMerchantTimer(markDismiss := false) {
    global ChatMonitor
    SetTimer(UpdateMerchantTimer, 0)
    if (markDismiss && ChatMonitor.LastMerchantVisiblePhrase != "") {
        ChatMonitor.LastMerchantDismissPhrase := ChatMonitor.LastMerchantVisiblePhrase
        ChatMonitor.LastMerchantDismissTick := A_TickCount
        ChatMonitor.LastMerchantDismissUntilTick := A_TickCount + ChatMonitor.MerchantDismissCooldownMs
    }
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
        EndMerchantTimer(false)
        return
    }

    remainingMs := ChatMonitor.MerchantAlertEndTick - A_TickCount
    if (remainingMs <= 0) {
        ChatMonitor.MerchantAlertText.Value := "0:00"
        EndMerchantTimer(false)
        return
    }

    remainingSec := Ceil(remainingMs / 1000)
    ChatMonitor.MerchantAlertText.Value := FormatSecondsCeil(remainingSec)
    SetMerchantBarVisual(remainingSec)
    if (ChatMonitor.MerchantAlertDurationMs > 0) {
        pct := Round((remainingMs / ChatMonitor.MerchantAlertDurationMs) * 100)
        ChatMonitor.MerchantAlertBar.Value := Max(0, Min(100, pct))
    }
}

SetMerchantBarVisual(remainingSec) {
    global ChatMonitor
    if !IsObject(ChatMonitor.MerchantAlertBar)
        return

    ; Visual urgency: green (normal), amber (last 60s), red (last 30s).
    state := "green"
    color := "5AC8FA"
    if (remainingSec <= 30) {
        state := "red"
        color := "E94B35"
    } else if (remainingSec <= 60) {
        state := "amber"
        color := "DDAA33"
    }

    if (ChatMonitor.MerchantAlertBarState = state)
        return
    ChatMonitor.MerchantAlertBar.Opt("c" color)
    ChatMonitor.MerchantAlertBarState := state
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
    return guessed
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
    if RegExMatch(t, "\bJEST[EAO0DPRF]?\b")
        return "JESTER"
    if RegExMatch(t, "\bM[A4]R[1IL]\b|\bMAR\b")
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
    normalizedName := NormalizeMerchantName(rawName, cleaned)
    if (normalizedName = "")
        return 0
    return {
        raw: rawName,
        name: normalizedName,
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
    if RegExMatch(name, "\bJEST[EAO0DPRF]?\b")
        return "JESTER"
    if RegExMatch(name, "\bM[A4]R[1IL]\b|\bMAR\b")
        return "MARI"
    if RegExMatch(name, "\bR[1I]N\b")
        return "RIN"

    ; Fallback: if known vendor exists elsewhere in OCR text, use it.
    for _, k in known {
        if InStr(txt, k)
            return k
    }
    return ""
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
    PlayTonePattern("merchant")
}

PlayEggAlertSound() {
    PlayTonePattern("egg")
}

PlayBiomeAlertSound() {
    PlayTonePattern("biome")
}

PlayTonePattern(patternName) {
    pattern := GetTonePattern(patternName)
    Critical("On")
    for _, toneSpec in pattern {
        SoundBeep(toneSpec.freq, toneSpec.dur)
        if (toneSpec.HasOwnProp("gap") && toneSpec.gap > 0)
            Sleep(toneSpec.gap)
    }
    Critical("Off")
}

GetTonePattern(patternName) {
    switch patternName {
        case "merchant":
            ; Short stepped pattern to grab attention without being too long.
            return [
                {freq: 700, dur: 120, gap: 35},
                {freq: 900, dur: 120, gap: 35},
                {freq: 1150, dur: 120, gap: 35},
                {freq: 900, dur: 120, gap: 0}
            ]
        case "egg":
            ; Bright, upward "rare spawn" pattern that stays distinct from merchant.
            return [
                {freq: 880, dur: 140, gap: 40},
                {freq: 1175, dur: 140, gap: 40},
                {freq: 1568, dur: 180, gap: 50},
                {freq: 2093, dur: 220, gap: 140},
                {freq: 1568, dur: 150, gap: 40},
                {freq: 2093, dur: 220, gap: 0}
            ]
        case "biome":
            return [
                {freq: 740, dur: 130, gap: 35},
                {freq: 988, dur: 130, gap: 35},
                {freq: 1319, dur: 180, gap: 80}
            ]
        default:
            return [{freq: 1000, dur: 140, gap: 0}]
    }
}

AppendDebugLine(line) {
    global ChatMonitor
    if !IsObject(ChatMonitor.DebugLines)
        ChatMonitor.DebugLines := []
    ChatMonitor.DebugLines.Push(line)
    ChatMonitor.DebugSeq += 1
    maxLines := ChatMonitor.DebugMaxLines
    rolled := false
    rolledCount := 0
    while (ChatMonitor.DebugLines.Length > maxLines) {
        ChatMonitor.DebugLines.RemoveAt(1)
        rolled := true
        rolledCount += 1
    }
    if rolled {
        ChatMonitor.DebugRolledCount += rolledCount
    }
}

DebugLog(msg, force := false) {
    global ChatMonitor, OCR_DebugLogPath
    try {
        RotateDebugLogIfNeeded()
        ts := FormatTime(, "yyyy-MM-dd HH:mm:ss")
        line := ts " | " msg
        AppendDebugLine(line)
        if (force || ChatMonitor.DebugEnabled)
            FileAppend(line "`r`n", OCR_DebugLogPath, "UTF-8-RAW")
    } catch Any {
    }
}

FormatLoopDebugSuffix() {
    global ChatMonitor
    loopDelta := ChatMonitor.LastLoopDeltaMs > 0 ? ChatMonitor.LastLoopDeltaMs : 0
    scanCfg := ChatMonitor.ScanInterval > 0 ? ChatMonitor.ScanInterval : 0
    pendingAge := ChatMonitor.OCRWorkerReqTick > 0 ? (A_TickCount - ChatMonitor.OCRWorkerReqTick) : 0
    return " | loopMs=" loopDelta " scanMs=" scanCfg " pendingAgeMs=" pendingAge
}

FormatOCRWorkerContextSuffix() {
    global ChatMonitor
    lastRespAge := ChatMonitor.OCRWorkerLastRespTick > 0 ? (A_TickCount - ChatMonitor.OCRWorkerLastRespTick) : -1
    reqAge := ChatMonitor.OCRWorkerReqTick > 0 ? (A_TickCount - ChatMonitor.OCRWorkerReqTick) : -1
    return " | pid=" ChatMonitor.OCRWorkerPid " pendingId=" ChatMonitor.OCRWorkerPendingId " lastRespAgeMs=" lastRespAge " reqAgeMs=" reqAge " restarts=" ChatMonitor.OCRWorkerRestartCount
}

ToggleOCRDebugLogging(*) {
    global ChatMonitor
    ChatMonitor.DebugEnabled := !ChatMonitor.DebugEnabled
    state := ChatMonitor.DebugEnabled ? "ON" : "OFF"
    DebugLog("debug logging toggled " state, true)
    UpdateLiveStatus("OCR Debug Logging: " state)
    SetTimer(() => UpdateLiveStatus(), -1500)
}

RotateDebugLogIfNeeded(maxBytes := 1048576) {
    global OCR_DebugLogPath
    if !FileExist(OCR_DebugLogPath)
        return
    try sz := FileGetSize(OCR_DebugLogPath)
    catch Any
        return
    if (sz <= maxBytes)
        return
    oldPath := OCR_DebugLogPath ".old"
    try FileDelete(oldPath)
    try FileMove(OCR_DebugLogPath, oldPath, 1)
}

TailDebugLog(maxLines := 220) {
    global ChatMonitor
    if !IsObject(ChatMonitor.DebugLines) || ChatMonitor.DebugLines.Length = 0
        return "(no debug output yet)"
    lines := ChatMonitor.DebugLines
    out := []
    start := Max(1, lines.Length - maxLines + 1)
    Loop (lines.Length - start + 1) {
        idx := start + A_Index - 1
        out.Push(lines[idx])
    }
    return out.Length ? StrJoin(out, "`r`n") : "(empty log)"
}

IsOCRDebugWindowVisible() {
    global ChatMonitor
    return IsObject(ChatMonitor.DebugWindow) && WinExist("ahk_id " ChatMonitor.DebugWindow.Hwnd)
}

ScrollDebugEditToEnd() {
    global ChatMonitor
    if !IsObject(ChatMonitor.DebugEdit)
        return
    try {
        rowCount := ChatMonitor.DebugEdit.GetCount()
        if (rowCount > 0)
            ChatMonitor.DebugEdit.Modify(rowCount, "Vis")
    }
}

SetControlRedraw(ctrlHwnd, on := true) {
    ; WM_SETREDRAW
    try DllCall("SendMessage", "Ptr", ctrlHwnd, "UInt", 0x000B, "Ptr", on ? 1 : 0, "Ptr", 0, "Ptr")
}

RefreshOCRDebugWindow(force := false, *) {
    global ChatMonitor
    if !IsObject(ChatMonitor.DebugEdit)
        return
    if !force && (ChatMonitor.DebugRenderedSeq = ChatMonitor.DebugSeq)
        return
    total := IsObject(ChatMonitor.DebugLines) ? ChatMonitor.DebugLines.Length : 0
    lv := ChatMonitor.DebugEdit
    hwnd := lv.Hwnd
    SetControlRedraw(hwnd, false)
    if (force || ChatMonitor.DebugRenderedSeq < 0 || ChatMonitor.DebugRenderedCount > total || ChatMonitor.DebugRenderedCount = 0) {
        while (lv.GetCount() > 0)
            lv.Delete()
        start := Max(1, total - ChatMonitor.DebugMaxLines + 1)
        if (start <= total) {
            Loop (total - start + 1) {
                idx := start + A_Index - 1
                lv.Add("", ChatMonitor.DebugLines[idx])
            }
        }
    } else {
        rolls := ChatMonitor.DebugRolledCount
        if (rolls > 0) {
            currentRows := lv.GetCount()
            if (rolls >= currentRows || currentRows <= 0) {
                while (lv.GetCount() > 0)
                    lv.Delete()
                start := Max(1, total - ChatMonitor.DebugMaxLines + 1)
                if (start <= total) {
                    Loop (total - start + 1) {
                        idx := start + A_Index - 1
                        lv.Add("", ChatMonitor.DebugLines[idx])
                    }
                }
            } else {
                Loop rolls
                    lv.Delete(1)
                start := Max(1, total - rolls + 1)
                Loop (total - start + 1) {
                    idx := start + A_Index - 1
                    lv.Add("", ChatMonitor.DebugLines[idx])
                }
            }
            ChatMonitor.DebugRolledCount := 0
        } else {
            start := ChatMonitor.DebugRenderedCount + 1
            if (start <= total) {
                Loop (total - start + 1) {
                    idx := start + A_Index - 1
                    lv.Add("", ChatMonitor.DebugLines[idx])
                }
            }
        }
    }
    SetControlRedraw(hwnd, true)
    try DllCall("RedrawWindow", "Ptr", hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x85)
    ChatMonitor.DebugRenderedSeq := ChatMonitor.DebugSeq
    ChatMonitor.DebugRenderedCount := total
    ChatMonitor.DebugRolledCount := 0
    autoScroll := IsObject(ChatMonitor.DebugAutoScrollChk) ? (ChatMonitor.DebugAutoScrollChk.Value = 1) : ChatMonitor.DebugAutoScroll
    if autoScroll
        ScrollDebugEditToEnd()
}

ClearOCRDebugLog(*) {
    global OCR_DebugLogPath, ChatMonitor
    ChatMonitor.DebugLines := []
    ChatMonitor.DebugSeq := 0
    ChatMonitor.DebugRenderedSeq := -1
    ChatMonitor.DebugRenderedCount := 0
    ChatMonitor.DebugRolledCount := 0
    try FileDelete(OCR_DebugLogPath)
    DebugLog("debug log cleared", true)
    RefreshOCRDebugWindow(true)
}

SetOCRDebugRefreshTimer() {
    global ChatMonitor
    SetTimer(OCRDebugWindowTick, 0)
    if (!IsObject(ChatMonitor.DebugWindow))
        return
    if !WinExist("ahk_id " ChatMonitor.DebugWindow.Hwnd)
        return
    if (ChatMonitor.DebugAutoRefresh)
        SetTimer(OCRDebugWindowTick, Max(100, ChatMonitor.DebugRefreshMs))
}

ToggleOCRDebugAutoRefresh(ctrl, *) {
    global ChatMonitor
    ChatMonitor.DebugAutoRefresh := (ctrl.Value = 1)
    SetOCRDebugRefreshTimer()
}

ToggleOCRDebugAutoScroll(ctrl, *) {
    global ChatMonitor
    ChatMonitor.DebugAutoScroll := (ctrl.Value = 1)
}

OCRDebugWindowTick() {
    RefreshOCRDebugWindow()
}

OCRDebugWindowResize(guiObj, minMax, width, height) {
    global ChatMonitor
    if (minMax = -1)
        return
    if !IsObject(ChatMonitor.DebugEdit)
        return
    newW := Max(200, width - 20)
    newH := Max(120, height - 54)
    ChatMonitor.DebugEdit.Move(10, 44, newW, newH)
    try ChatMonitor.DebugEdit.ModifyCol(1, Max(120, newW - 24))
}

ToggleOCRDebugWindow(*) {
    global ChatMonitor
    if !IsObject(ChatMonitor.DebugWindow) {
        g := Gui("+Resize +AlwaysOnTop", "OCR Worker Debug")
        g.SetFont("s9", "Consolas")
        g.Add("Button", "x10 y10 w90 h26", "Refresh").OnEvent("Click", (*) => RefreshOCRDebugWindow(true))
        g.Add("Button", "x110 y10 w90 h26", "Clear Log").OnEvent("Click", ClearOCRDebugLog)
        ChatMonitor.DebugAutoRefreshChk := g.Add("Checkbox", "x220 y14 w110 h20", "Auto Refresh")
        ChatMonitor.DebugAutoRefreshChk.Value := ChatMonitor.DebugAutoRefresh ? 1 : 0
        ChatMonitor.DebugAutoRefreshChk.OnEvent("Click", ToggleOCRDebugAutoRefresh)
        ChatMonitor.DebugAutoScrollChk := g.Add("Checkbox", "x340 y14 w100 h20", "Auto Scroll")
        ChatMonitor.DebugAutoScrollChk.Value := ChatMonitor.DebugAutoScroll ? 1 : 0
        ChatMonitor.DebugAutoScrollChk.OnEvent("Click", ToggleOCRDebugAutoScroll)
        ChatMonitor.DebugEdit := g.Add("ListView", "x10 y44 w860 h420 -Multi -Hdr", ["Log"])
        ChatMonitor.DebugEdit.ModifyCol(1, 840)
        g.OnEvent("Size", OCRDebugWindowResize)
        g.OnEvent("Close", (*) => (g.Hide(), SetTimer(OCRDebugWindowTick, 0)))
        ChatMonitor.DebugWindow := g
    }
    if WinExist("ahk_id " ChatMonitor.DebugWindow.Hwnd) {
        ChatMonitor.DebugWindow.Hide()
        SetTimer(OCRDebugWindowTick, 0)
        return
    }
    ChatMonitor.DebugWindow.Show("w880 h480")
    RefreshOCRDebugWindow(true)
    SetOCRDebugRefreshTimer()
}

StartOCRWorker(startCause := "initial") {
    global ChatMonitor, OCR_WorkerScriptPath, OCR_RequestPath, OCR_ResponseMetaPath
    global OCR_OutputPath, OCR_ErrorPath, OCR_HeartbeatPath, OCR_StopPath

    if !EnsureNativeOCRWorkerScript() {
        DebugLog("StartOCRWorker failed cause='" startCause "' worker script generation failed" . FormatOCRWorkerContextSuffix(), true)
        return false
    }

    ; Clean stale IPC files so the next response always matches this worker session.
    for path in [OCR_StopPath, OCR_RequestPath, OCR_ResponseMetaPath, OCR_OutputPath, OCR_ErrorPath, OCR_HeartbeatPath] {
        try FileDelete(path)
    }

    cmd := 'powershell -NoProfile -ExecutionPolicy Bypass -File "' OCR_WorkerScriptPath '"'
        . ' -ReqPath "' OCR_RequestPath '"'
        . ' -RespMetaPath "' OCR_ResponseMetaPath '"'
        . ' -OutPath "' OCR_OutputPath '"'
        . ' -ErrPath "' OCR_ErrorPath '"'
        . ' -HeartbeatPath "' OCR_HeartbeatPath '"'
        . ' -StopPath "' OCR_StopPath '"'
        . ' -PollMs 20'

    pid := 0
    try Run(cmd, , "Hide", &pid)
    catch Any {
        DebugLog("StartOCRWorker failed cause='" startCause "' Run() exception" . FormatOCRWorkerContextSuffix(), true)
        return false
    }

    if (pid <= 0) {
        DebugLog("StartOCRWorker failed cause='" startCause "' pid=0" . FormatOCRWorkerContextSuffix(), true)
        return false
    }

    ChatMonitor.OCRWorkerPid := pid
    ChatMonitor.OCRWorkerPendingId := 0
    ChatMonitor.OCRWorkerReqTick := 0
    ChatMonitor.OCRWorkerLastRespTick := 0
    ChatMonitor.OCRWorkerWriteFailCount := 0
    ChatMonitor.OCRWorkerStartTick := A_TickCount
    UpdateLiveStatus("Merchant OCR: warming up...")
    DebugLog("StartOCRWorker ok cause='" startCause "' pid=" pid . FormatOCRWorkerContextSuffix(), true)
    return true
}

StopOCRWorker(reason := "") {
    global ChatMonitor, OCR_StopPath
    pid := ChatMonitor.OCRWorkerPid

    if (pid > 0 && ProcessExist(pid)) {
        try FileDelete(OCR_StopPath)
        try {
            f := FileOpen(OCR_StopPath, "w", "UTF-8")
            f.Write("stop")
            f.Close()
        }
        try ProcessWaitClose(pid, 1)
        if ProcessExist(pid)
            try ProcessClose(pid)
    }

    ChatMonitor.OCRWorkerPid := 0
    ChatMonitor.OCRWorkerPendingId := 0
    ChatMonitor.OCRWorkerReqTick := 0
    ChatMonitor.OCRWorkerLastRespTick := 0
    ChatMonitor.OCRWorkerWriteFailCount := 0
    ChatMonitor.OCRWorkerStartTick := 0
    ChatMonitor.OCRWorkerLastStopReason := reason
    DebugLog("StopOCRWorker reason='" reason "' pid=" pid . FormatOCRWorkerContextSuffix(), true)
}

RestartOCRWorker(reason := "") {
    global ChatMonitor
    StopOCRWorker("restart:" reason)
    Sleep(80)
    ChatMonitor.OCRWorkerRestartCount += 1
    ChatMonitor.OCRWorkerLastRestartReason := reason
    UpdateLiveStatus("OCR restart: " reason)
    if !StartOCRWorker("restart:" reason) {
        ChatMonitor.LastOCRError := "OCR worker failed to start (" reason ")"
        DebugLog("RestartOCRWorker failed reason='" reason "'" . FormatOCRWorkerContextSuffix(), true)
        return false
    }
    DebugLog("RestartOCRWorker ok reason='" reason "'" . FormatOCRWorkerContextSuffix(), true)
    return true
}

GetOCRWorkerHeartbeatAgeMs() {
    global OCR_HeartbeatPath
    if !FileExist(OCR_HeartbeatPath)
        return 2147483647
    try hbTime := FileGetTime(OCR_HeartbeatPath, "M")
    catch Any
        return 2147483647
    if (hbTime = "")
        return 2147483647

    ageSec := DateDiff(A_Now, hbTime, "Seconds")
    if !IsNumber(ageSec)
        return 2147483647
    if (ageSec < 0)
        ageSec := 0
    return Integer(ageSec * 1000)
}

EnsureOCRWorkerRunning() {
    global ChatMonitor

    if (ChatMonitor.OCRWorkerPid <= 0 || !ProcessExist(ChatMonitor.OCRWorkerPid)) {
        cause := (ChatMonitor.OCRWorkerPid > 0) ? "worker process missing" : "worker not running"
        DebugLog("EnsureOCRWorkerRunning: " cause . FormatOCRWorkerContextSuffix(), true)
        if !StartOCRWorker(cause) {
            ChatMonitor.LastOCRError := "OCR worker is not running"
            DebugLog("EnsureOCRWorkerRunning: start failed", true)
            return false
        }
    }

    if (ChatMonitor.OCRWorkerStartTick > 0
        && A_TickCount - ChatMonitor.OCRWorkerStartTick > ChatMonitor.OCRWorkerRecycleMs) {
        DebugLog("EnsureOCRWorkerRunning: periodic recycle", true)
        return RestartOCRWorker("periodic recycle")
    }

    ; Startup grace: let worker initialize and create heartbeat file before judging liveness.
    if (ChatMonitor.OCRWorkerStartTick > 0
        && A_TickCount - ChatMonitor.OCRWorkerStartTick < ChatMonitor.OCRWorkerStartupGraceMs) {
        return true
    }

    ; If we recently received a valid response, worker is alive regardless of heartbeat file staleness.
    if (ChatMonitor.OCRWorkerLastRespTick > 0
        && A_TickCount - ChatMonitor.OCRWorkerLastRespTick <= (ChatMonitor.OCRWorkerHeartbeatTimeoutMs * 2)) {
        return true
    }

    ; Heartbeat file can be noisy/unreliable on some systems (especially Win10 laptops).
    ; We rely on request-timeout recovery in ChatMonitorLoop + periodic recycle.
    return true
}

QueueOCRWorkerRequest() {
    global ChatMonitor, OCR_RequestPath
    if (ChatMonitor.ChatBoxX2 - ChatMonitor.ChatBoxX1 <= 0 || ChatMonitor.ChatBoxY2 - ChatMonitor.ChatBoxY1 <= 0)
        return false

    reqId := ChatMonitor.OCRWorkerReqSeq + 1
    ChatMonitor.OCRWorkerReqSeq := reqId

    payload := reqId "|"
        . Integer(ChatMonitor.ChatBoxX1) "|"
        . Integer(ChatMonitor.ChatBoxY1) "|"
        . Integer(ChatMonitor.ChatBoxX2) "|"
        . Integer(ChatMonitor.ChatBoxY2)

    writeOk := false
    Loop 5 {
        try {
            f := FileOpen(OCR_RequestPath, "w", "UTF-8-RAW")
            f.Write(payload)
            f.Close()
            writeOk := true
            break
        } catch Any {
            Sleep(15)
        }
    }
    if !writeOk {
        ChatMonitor.OCRWorkerWriteFailCount += 1
        ChatMonitor.LastOCRError := "Queue request write failed"
        DebugLog("queue failed reqId=" reqId " (write error #" ChatMonitor.OCRWorkerWriteFailCount ")", true)
        return false
    }
    ChatMonitor.OCRWorkerWriteFailCount := 0

    ChatMonitor.OCRWorkerPendingId := reqId
    ChatMonitor.OCRWorkerReqTick := A_TickCount
    DebugLog("queue reqId=" reqId " box=" ChatMonitor.ChatBoxX1 "," ChatMonitor.ChatBoxY1 "," ChatMonitor.ChatBoxX2 "," ChatMonitor.ChatBoxY2 . FormatLoopDebugSuffix())
    return true
}

TryReadOCRWorkerResponse(&ocrText, &status := "", &durationMs := 0) {
    global ChatMonitor, OCR_ResponseMetaPath, OCR_OutputPath, OCR_ErrorPath
    ocrText := ""
    status := ""
    durationMs := 0

    if !FileExist(OCR_ResponseMetaPath)
        return false

    try metaRaw := Trim(FileRead(OCR_ResponseMetaPath, "UTF-8"))
    catch Any
        return false
    metaRaw := RegExReplace(metaRaw, "^\x{FEFF}")
    if (metaRaw = "")
        return false

    parts := StrSplit(metaRaw, "|")
    if (parts.Length < 2 || !IsNumber(parts[1]))
        return false

    respId := Integer(parts[1])
    if (respId <= ChatMonitor.OCRWorkerLastRespId)
        return false

    ; Consume only the currently pending request response.
    if (ChatMonitor.OCRWorkerPendingId <= 0 || respId != ChatMonitor.OCRWorkerPendingId)
        return false

    ChatMonitor.OCRWorkerLastRespId := respId
    ChatMonitor.OCRWorkerLastRespTick := A_TickCount
    status := parts[2]
    if (parts.Length >= 3 && IsNumber(parts[3]))
        durationMs := Integer(parts[3])
    ChatMonitor.OCRWorkerLastDurationMs := durationMs

    if FileExist(OCR_ErrorPath) {
        try ChatMonitor.LastOCRError := Trim(FileRead(OCR_ErrorPath, "UTF-8"))
    } else {
        ChatMonitor.LastOCRError := ""
    }

    if FileExist(OCR_OutputPath) {
        try ocrText := Trim(FileRead(OCR_OutputPath, "UTF-8"))
    }
    DebugLog("resp reqId=" respId " status=" status " ocrMs=" durationMs " textLen=" StrLen(ocrText) . FormatLoopDebugSuffix())

    return true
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

ParseEggSpawn(text) {
    global EggEventConfig
    LoadEventEggConfig()
    normalized := RegExReplace(text, "\r\n?|\n", "`n")
    ; Stop before the next bracketed system message so biome text does not get folded into the egg name.
    pattern := "im)\[\s*egg\s+spawned\s*\]\s*:\s*([^\r\n]+?)(?=\s+\[[^\]\r\n]{2,40}\]\s*:|$)"
    if !RegExMatch(normalized, pattern, &m)
        return 0

    eggMessage := Trim(m[1], " `t[](){}<>")
    fullMatch := Trim(m[0])
    if (eggMessage = "")
        eggMessage := "Unknown egg"

    normMessage := NormalizeEggEventMessage(eggMessage)
    auraName := eggMessage
    auraColor := "F6D365"
    if (EggEventConfig.Has(normMessage)) {
        entry := EggEventConfig[normMessage]
        auraName := entry.aura
        auraColor := entry.color
    }

    return {
        raw: eggMessage,
        name: auraName,
        spawnText: eggMessage,
        color: auraColor,
        match: fullMatch
    }
}

ParseRareBiomeSpawn(text) {
    global BiomeEventConfig
    LoadEventBiomeConfig()
    normalized := NormalizeBiomeEventMessage(RegExReplace(text, "\r\n?|\n", "`n"))
    for startMessage, entry in BiomeEventConfig {
        if InStr(normalized, startMessage) {
            return {
                name: entry.name,
                startText: startMessage,
                color: entry.color,
                match: startMessage
            }
        }
    }
    return 0
}

FindOCRTriggers(text) {
    recentText := GetRecentOCRText(text, ChatMonitor.MerchantFreshLines)
    if (recentText = "")
        return []

    triggers := []

    spawn := ParseMerchantSpawn(recentText)
    if IsObject(spawn) {
        triggers.Push({
            phrase: spawn.match,
            action: "merchant_timer",
            merchantName: spawn.name,
            merchantColor: MerchantColorForName(spawn.name)
        })
    } else if (RegExMatch(recentText, "i)\bmerchant\b") && RegExMatch(recentText, "i)\bhas\s+arrived\b")) {
        ; OCR fallback when punctuation is mangled but event text exists.
        fallbackName := ExtractMerchantName(recentText)
        if (fallbackName != "") {
            triggers.Push({
                phrase: "[Merchant]: has arrived:" fallbackName,
                action: "merchant_timer",
                merchantName: fallbackName,
                merchantColor: MerchantColorForName(fallbackName)
            })
        }
    }

    eggSpawn := ParseEggSpawn(recentText)
    if IsObject(eggSpawn) {
        triggers.Push({
            phrase: "egg:" eggSpawn.spawnText,
            action: "egg_alert",
            eggName: eggSpawn.name,
            eggColor: eggSpawn.color,
            eggSpawnText: eggSpawn.spawnText
        })
    }

    biomeSpawn := ParseRareBiomeSpawn(recentText)
    if IsObject(biomeSpawn) {
        triggers.Push({
            phrase: "biome:" biomeSpawn.match,
            action: "biome_alert",
            biomeName: biomeSpawn.name,
            biomeColor: biomeSpawn.color,
            biomeStartText: biomeSpawn.startText
        })
    }

    return triggers
}

HasTriggerAction(triggers, actionName) {
    if !IsObject(triggers)
        return false
    for _, trigger in triggers {
        if (IsObject(trigger) && trigger.action = actionName)
            return true
    }
    return false
}

ChatMonitorLoop() {
    global ChatMonitor, Toggles, LiveBar
    try {
        if (ChatMonitor.LastLoopTick > 0)
            ChatMonitor.LastLoopDeltaMs := A_TickCount - ChatMonitor.LastLoopTick
        ChatMonitor.LastLoopTick := A_TickCount

        if (!ChatMonitor.Enabled)
            return
        
        if (ChatMonitor.ChatBoxX2 - ChatMonitor.ChatBoxX1 <= 0) {
            if (Toggles.Press || Toggles.Click || Toggles.Craft) {
                UpdateLiveStatus("⚠ ChatBox not drawn - monitor skipped")
            }
            return
        }
        
        if !EnsureOCRWorkerRunning() {
            ; Fallback path keeps monitor usable if worker startup fails.
            ocrText := CaptureAndOCR()
            if (ocrText = "")
                return
            triggers := FindOCRTriggers(ocrText)
            if (triggers.Length > 0) {
                for _, trigger in triggers {
                    DebugLog("fallback trigger action=" trigger.action " phrase='" trigger.phrase "'")
                    FireChatTrigger(trigger, ocrText)
                }
            }
            else if (ChatMonitor.LastMerchantSeenTick > 0
                && A_TickCount - ChatMonitor.LastMerchantSeenTick > ChatMonitor.MerchantResetAfterNoMatchMs)
                ChatMonitor.LastMerchantSeenTick := 0
            if !HasTriggerAction(triggers, "egg_alert")
                && ChatMonitor.LastEggSeenTick > 0
                && A_TickCount - ChatMonitor.LastEggSeenTick > ChatMonitor.EggResetAfterNoMatchMs {
                ChatMonitor.LastEggSeenTick := 0
                ChatMonitor.LastEggVisiblePhrase := ""
            }
            if !HasTriggerAction(triggers, "biome_alert")
                && ChatMonitor.LastBiomeSeenTick > 0
                && A_TickCount - ChatMonitor.LastBiomeSeenTick > ChatMonitor.BiomeResetAfterNoMatchMs {
                ChatMonitor.LastBiomeSeenTick := 0
                ChatMonitor.LastBiomeVisiblePhrase := ""
            }
            return
        }
    
        if (ChatMonitor.OCRWorkerPendingId > 0) {
            if TryReadOCRWorkerResponse(&ocrText, &status, &ocrMs) {
                ChatMonitor.OCRWorkerPendingId := 0
                ChatMonitor.OCRWorkerReqTick := 0
                ChatMonitor.OCRWorkerLastWaitLogTick := 0
                if (status = "ok" && ocrText != "") {
                    triggers := FindOCRTriggers(ocrText)
                    if (triggers.Length > 0) {
                        for _, trigger in triggers {
                            DebugLog("worker trigger action=" trigger.action " phrase='" trigger.phrase "'")
                            FireChatTrigger(trigger, ocrText)
                        }
                    }
                    else if (ChatMonitor.LastMerchantSeenTick > 0
                        && A_TickCount - ChatMonitor.LastMerchantSeenTick > ChatMonitor.MerchantResetAfterNoMatchMs)
                        ChatMonitor.LastMerchantSeenTick := 0
                    if !HasTriggerAction(triggers, "egg_alert")
                        && ChatMonitor.LastEggSeenTick > 0
                        && A_TickCount - ChatMonitor.LastEggSeenTick > ChatMonitor.EggResetAfterNoMatchMs {
                        ChatMonitor.LastEggSeenTick := 0
                        ChatMonitor.LastEggVisiblePhrase := ""
                    }
                    if !HasTriggerAction(triggers, "biome_alert")
                        && ChatMonitor.LastBiomeSeenTick > 0
                        && A_TickCount - ChatMonitor.LastBiomeSeenTick > ChatMonitor.BiomeResetAfterNoMatchMs {
                        ChatMonitor.LastBiomeSeenTick := 0
                        ChatMonitor.LastBiomeVisiblePhrase := ""
                    }
                }
            } else {
                if (ChatMonitor.OCRWorkerReqTick > 0) {
                    waitAge := A_TickCount - ChatMonitor.OCRWorkerReqTick
                    if (ChatMonitor.OCRWorkerLastWaitLogTick <= 0
                        || A_TickCount - ChatMonitor.OCRWorkerLastWaitLogTick >= 2000) {
                        DebugLog("waiting reqId=" ChatMonitor.OCRWorkerPendingId " ageMs=" waitAge)
                        ChatMonitor.OCRWorkerLastWaitLogTick := A_TickCount
                    }
                }

                if (ChatMonitor.OCRWorkerReqTick > 0
                    && A_TickCount - ChatMonitor.OCRWorkerReqTick > ChatMonitor.OCRWorkerTimeoutMs
                    && !(ChatMonitor.OCRWorkerStartTick > 0
                        && A_TickCount - ChatMonitor.OCRWorkerStartTick < ChatMonitor.OCRWorkerStartupGraceMs)) {
                    DebugLog("request timeout reqId=" ChatMonitor.OCRWorkerPendingId " ageMs=" (A_TickCount - ChatMonitor.OCRWorkerReqTick), true)
                    RestartOCRWorker("request timeout")
                }
                return
            }
        }

        if !QueueOCRWorkerRequest()
            DebugLog("ChatMonitorLoop: queue request skipped/failed", true)
    } catch Any as e {
        DebugLog("ChatMonitorLoop exception: " e.Message " @line " e.Line, true)
    }
}

