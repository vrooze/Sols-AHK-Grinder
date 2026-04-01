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
    try {
        FileInstall("assets\\fa7-s900.otf", FontFile, 1)
    } catch Any {
        extractOk := false
    }
    try {
        FileInstall("assets\\solsrng.png", LogoFile, 1)
    } catch Any {
        extractOk := false
    }

    ; Fallback path: loose files under assets\ next to EXE/script.
    if (!isHealthy(FontFile) && FileExist(A_ScriptDir "\assets\fa7-s900.otf"))
        FileCopy(A_ScriptDir "\assets\fa7-s900.otf", FontFile, 1)
    if (!isHealthy(LogoFile) && FileExist(A_ScriptDir "\assets\solsrng.png"))
        FileCopy(A_ScriptDir "\assets\solsrng.png", LogoFile, 1)

    if (isHealthy(FontFile) && isHealthy(LogoFile)) {
        f := FileOpen(VersionFile, "w")
        f.Write(RESOURCE_VERSION)
        f.Close()
        return true
    }

    msg := "Resource extraction failed.`n`n"
    msg .= "Expected files:`n- " FontFile "`n- " LogoFile "`n`n"
    msg .= "Ship EXE with embedded resources or place assets\\fa7-s900.otf and assets\\solsrng.png next to the EXE."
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
global OCR_WorkerScriptPath := AssetDir "\native_ocr_worker.ps1"
global OCR_OutputPath := AssetDir "\ocr_output.txt"
global OCR_ErrorPath := AssetDir "\ocr_error.txt"
global OCR_RequestPath := AssetDir "\ocr_request.txt"
global OCR_ResponseMetaPath := AssetDir "\ocr_response_meta.txt"
global OCR_HeartbeatPath := AssetDir "\ocr_worker_heartbeat.txt"
global OCR_StopPath := AssetDir "\ocr_worker_stop.txt"
global OCR_DebugLogPath := A_ScriptDir "\ocr_worker_debug.log"
global EventEggsConfigPath := A_ScriptDir "\event_eggs.ini"
global EventBiomesConfigPath := A_ScriptDir "\event_biomes.ini"
global ReloadStatePath := AssetDir "\reload_state.ini"
global Data    := {
    PressKey: "e", PressModCtrl: 0, PressModShift: 0, PressModAlt: 0, PressDel: 5000, 
    ClickStepDel: 100, ClickLoopDel: 500, 
    CraftStepDel: 200, CraftLoopDel: 600,
    MoveSpeed: 0, CraftTarget: 0,
    HoldDuration: 80 
}

global NotificationProviders := ["Discord", "Pushover", "Slack", "ntfy", "Generic JSON"]
global EggEventConfig := Map()
global EggEventConfigLoaded := false
global BiomeEventConfig := Map()
global BiomeEventConfigLoaded := false
global NotificationTargets := Map()
global NotificationConfig := {
    TargetList: [],
    SelectedTarget: "",
    MerchantEnabled: true,
    EggEnabled: true,
    BiomeEnabled: true,
    NotifyMari: false,
    NotifyRin: true,
    NotifyJester: true,
    Window: 0,
    TargetDrop: 0,
    TargetNameEdit: 0,
    TargetEnabledChk: 0,
    EndpointLabel: 0,
    ProviderDrop: 0,
    UrlEdit: 0,
    UsernameLabel: 0,
    UsernameEdit: 0,
    MentionLabel: 0,
    MentionEdit: 0,
    PushoverGroup: 0,
    PushoverTokenLabel: 0,
    PushoverTokenEdit: 0,
    PushoverUserLabel: 0,
    PushoverUserEdit: 0,
    PushoverDeviceLabel: 0,
    PushoverDeviceEdit: 0,
    PushoverPriorityLabel: 0,
    PushoverPriorityDrop: 0,
    PushoverSoundLabel: 0,
    PushoverSoundEdit: 0,
    NotifyGroup: 0,
    MerchantFilterGroup: 0,
    HelpText: 0,
    TestBtn: 0,
    CloseBtn: 0,
    MerchantChk: 0,
    EggChk: 0,
    BiomeChk: 0,
    MariChk: 0,
    RinChk: 0,
    JesterChk: 0
}

EnsureEventEggConfig() {
    global EventEggsConfigPath
    if FileExist(EventEggsConfigPath)
        return true

    lines := [
        "[event:Eggs]",
        "Version=2026 Easter Event",
        "EntryList=SpecialGeneric|Andromeda|Angelic|Blooming|Forest|Sky|V2|Dreamer",
        "",
        "[egg:SpecialGeneric]",
        "Message=A special egg has spawned.",
        "Aura=Hatchwarden / EMPEROR EMPEROR",
        "Color=9FD36D",
        "Notes=Ambiguous shared spawn text from the wiki for Hatch Egg and Royal Egg.",
        "",
        "[egg:Andromeda]",
        "Message='Am I in spaaaace right now?!'",
        "Aura=Eggsistence",
        "Color=6FA8FF",
        "",
        "[egg:Angelic]",
        "Message='Holy Eggsus.'",
        "Aura=Revive",
        "Color=F6F1B5",
        "",
        "[egg:Blooming]",
        "Message=Don't forget to water the 'small plant'.",
        "Aura=EGGORE EGGORE",
        "Color=6FD98C",
        "",
        "[egg:Forest]",
        "Message='Let's have an egg hunt here!'",
        "Aura=E ostre",
        "Color=79C45B",
        "",
        "[egg:Sky]",
        "Message=Scanning. Egg cannon charging 2000%.",
        "Aura=EGGIS EGGIS",
        "Color=65D6FF",
        "",
        "[egg:V2]",
        "Message=Preparing Protocol. 'Do you want to be my friend?'",
        "Aura=Y.O.L.K.E.G.G.",
        "Color=7E9BFF",
        "",
        "[egg:Dreamer]",
        "Message='Wait, am I still dreaming?'",
        "Aura=[Sky Festival]",
        "Color=D8A8FF"
    ]

    try {
        f := FileOpen(EventEggsConfigPath, "w", "UTF-8")
        for _, line in lines
            f.Write(line "`r`n")
        f.Close()
        return true
    } catch Any {
        return false
    }
}

LoadEventEggConfig(force := false) {
    global EventEggsConfigPath, EggEventConfig, EggEventConfigLoaded
    if (EggEventConfigLoaded && !force)
        return true
    if !EnsureEventEggConfig()
        return false

    cfg := Map()
    entryList := IniRead(EventEggsConfigPath, "event:Eggs", "EntryList", "")
    for _, key in StrSplit(entryList, "|") {
        entryKey := Trim(key)
        if (entryKey = "")
            continue
        section := "egg:" entryKey
        message := Trim(IniRead(EventEggsConfigPath, section, "Message", ""))
        if (message = "")
            continue
        cfg[NormalizeEggEventMessage(message)] := {
            key: entryKey,
            aura: Trim(IniRead(EventEggsConfigPath, section, "Aura", "Unknown Egg")),
            color: NormalizeHexColor(IniRead(EventEggsConfigPath, section, "Color", "F6D365")),
            notes: IniRead(EventEggsConfigPath, section, "Notes", "")
        }
    }
    EggEventConfig := cfg
    EggEventConfigLoaded := true
    return true
}

NormalizeEggEventMessage(message) {
    return Trim(RegExReplace(message, "\s+", " "))
}

EnsureEventBiomeConfig() {
    global EventBiomesConfigPath
    if FileExist(EventBiomesConfigPath)
        return true

    lines := [
        "[event:Biomes]",
        "Version=Rare Biomes",
        "EntryList=Dreamspace|Glitched|Cyberspace",
        "",
        "[biome:Dreamspace]",
        "StartMessage=[Dreamspace]: You begin to feel sleepy...",
        "EndMessage=[Dreamspace]: Waking up...",
        "Name=DREAMSPACE",
        "Color=D8A8FF",
        "",
        "[biome:Glitched]",
        "StartMessage=[Manager]: Unexpected error occurred. [Code 404]",
        "EndMessage=[Manager]: [Code 404] has resolved.",
        "Name=GLITCHED",
        "Color=FF6B8F",
        "Notes=Wiki notes the chatbox messages were removed, so this is kept configurable in case your server/client still shows them.",
        "",
        "[biome:Cyberspace]",
        "StartMessage=[Cyberspace]: Signal_Received | From: Island_SOL",
        "EndMessage=[Cyberspace]: Signal Lost.",
        "Name=CYBERSPACE",
        "Color=65D6FF"
    ]

    try {
        f := FileOpen(EventBiomesConfigPath, "w", "UTF-8")
        for _, line in lines
            f.Write(line "`r`n")
        f.Close()
        return true
    } catch Any {
        return false
    }
}

LoadEventBiomeConfig(force := false) {
    global EventBiomesConfigPath, BiomeEventConfig, BiomeEventConfigLoaded
    if (BiomeEventConfigLoaded && !force)
        return true
    if !EnsureEventBiomeConfig()
        return false

    cfg := Map()
    entryList := IniRead(EventBiomesConfigPath, "event:Biomes", "EntryList", "")
    for _, key in StrSplit(entryList, "|") {
        entryKey := Trim(key)
        if (entryKey = "")
            continue
        section := "biome:" entryKey
        startMessage := Trim(IniRead(EventBiomesConfigPath, section, "StartMessage", ""))
        if (startMessage = "")
            continue
        cfg[NormalizeBiomeEventMessage(startMessage)] := {
            key: entryKey,
            name: Trim(IniRead(EventBiomesConfigPath, section, "Name", entryKey)),
            color: NormalizeHexColor(IniRead(EventBiomesConfigPath, section, "Color", "F6D365")),
            endMessage: Trim(IniRead(EventBiomesConfigPath, section, "EndMessage", "")),
            notes: IniRead(EventBiomesConfigPath, section, "Notes", "")
        }
    }
    BiomeEventConfig := cfg
    BiomeEventConfigLoaded := true
    return true
}

NormalizeBiomeEventMessage(message) {
    return Trim(RegExReplace(message, "\s+", " "))
}

NormalizeHexColor(color, fallback := "F6D365") {
    c := StrUpper(Trim(color))
    c := RegExReplace(c, "^#")
    if RegExMatch(c, "^[0-9A-F]{6}$")
        return c
    return fallback
}

; ==============================================================================
; CHAT MONITOR ADDON - OCR-BASED TRIGGER DETECTION
; ==============================================================================
global ChatMonitor := {
    Enabled: false,
    ChatBoxX1: 0, ChatBoxY1: 0, ChatBoxX2: 500, ChatBoxY2: 500,
    ScanInterval: 1000,  ; milliseconds
    MerchantCooldownMs: 300000, ; 5 minutes between merchant alerts
    MerchantRetriggerMinMs: 30000, ; hard floor to prevent immediate duplicate re-alerts
    MerchantTimerSec: 175, ; default merchant countdown (2:55)
    MerchantFreshLines: 6, ; only scan recent OCR lines to avoid stale chat triggers
    MerchantResetAfterNoMatchMs: 2500, ; clear visible merchant state after text has been absent briefly
    EggResetAfterNoMatchMs: 2500, ; clear visible egg state after the line has scrolled away briefly
    BiomeResetAfterNoMatchMs: 2500, ; clear visible biome state after the line has scrolled away briefly
    MerchantDismissCooldownMs: 300000, ; 5 minutes after manually dismissing the merchant alert
    EggDismissCooldownMs: 300000, ; 5 minutes after manually dismissing an egg alert
    BiomeDismissCooldownMs: 300000, ; 5 minutes after manually dismissing a biome alert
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
    MerchantAlertBarState: "",
    MerchantAlertDismissIcon: 0,
    LastMerchantVisiblePhrase: "",
    LastMerchantDismissTick: 0,
    LastMerchantDismissUntilTick: 0,
    LastMerchantDismissPhrase: "",
    EggAlertGui: 0,
    EggAlertTitleText: 0,
    EggAlertBodyText: 0,
    EggAlertDismissIcon: 0,
    EggAlertActive: false,
    EggAlarmRepeatMs: 2500,
    LastEggSeenTick: 0,
    LastEggVisiblePhrase: "",
    LastEggDismissTick: 0,
    LastEggDismissUntilTick: 0,
    LastEggDismissPhrase: "",
    BiomeAlertGui: 0,
    BiomeAlertTitleText: 0,
    BiomeAlertBodyText: 0,
    BiomeAlertDismissIcon: 0,
    BiomeAlertActive: false,
    LastBiomeSeenTick: 0,
    LastBiomeVisiblePhrase: "",
    LastBiomeDismissTick: 0,
    LastBiomeDismissUntilTick: 0,
    LastBiomeDismissPhrase: "",
    LastMerchantTriggerTick: 0,
    LastMerchantHardTriggerTick: 0,
    LastMerchantSeenTick: 0,
    LastOCRError: "",
    OCRWorkerPid: 0,
    OCRWorkerPendingId: 0,
    OCRWorkerReqSeq: 0,
    OCRWorkerReqTick: 0,
    OCRWorkerLastRespId: 0,
    OCRWorkerLastRespTick: 0,
    OCRWorkerLastDurationMs: 0,
    OCRWorkerLastWaitLogTick: 0,
    OCRWorkerWriteFailCount: 0,
    OCRWorkerStartTick: 0,
    OCRWorkerRestartCount: 0,
    OCRWorkerLastRestartReason: "",
    OCRWorkerLastStopReason: "",
    OCRWorkerTimeoutMs: 45000,
    OCRWorkerStartupGraceMs: 60000,
    OCRWorkerHeartbeatTimeoutMs: 20000,
    OCRWorkerRecycleMs: 7200000,
    DebugEnabled: false,
    DebugAutoRefresh: true,
    DebugAutoScroll: true,
    DebugRefreshMs: 250,
    DebugMaxLines: 500,
    DebugLines: [],
    DebugSeq: 0,
    DebugRenderedSeq: 0,
    DebugRenderedCount: 0,
    DebugRolledCount: 0,
    DebugWindow: 0,
    DebugStatusText: 0,
    DebugEdit: 0,
    DebugAutoRefreshChk: 0,
    DebugAutoScrollChk: 0,
    LastLoopTick: 0,
    LastLoopDeltaMs: 0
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

CleanupOCRWorker(*) {
    try StopOCRWorker("exit")
}

OnExit(CleanupOCRWorker)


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

EnsureNativeOCRWorkerScript() {
    global OCR_WorkerScriptPath

    workerLines := [
        "[CmdletBinding()]",
        "param(",
        "    [Parameter(Mandatory=$true)][string]$ReqPath,",
        "    [Parameter(Mandatory=$true)][string]$RespMetaPath,",
        "    [Parameter(Mandatory=$true)][string]$OutPath,",
        "    [Parameter(Mandatory=$true)][string]$ErrPath,",
        "    [Parameter(Mandatory=$true)][string]$HeartbeatPath,",
        "    [Parameter(Mandatory=$true)][string]$StopPath,",
        "    [int]$PollMs = 20",
        ")",
        "",
        "$ErrorActionPreference = 'Stop'",
        "$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)",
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
        "function Touch-Heartbeat {",
        "    Safe-WriteAllText -Path $HeartbeatPath -Content (Get-Date -Format 'yyyyMMddHHmmss')",
        "}",
        "",
        "function Safe-WriteAllText([string]$Path, [string]$Content, [int]$Attempts = 5, [int]$DelayMs = 25) {",
        "    for ($i = 0; $i -lt $Attempts; $i++) {",
        "        try {",
        "            [IO.File]::WriteAllText($Path, $Content, $Utf8NoBom)",
        "            return $true",
        "        } catch {",
        "            if ($i -ge ($Attempts - 1)) { throw }",
        "            Start-Sleep -Milliseconds $DelayMs",
        "        }",
        "    }",
        "    return $false",
        "}",
        "",
        "function Safe-ReadAllText([string]$Path, [int]$Attempts = 5, [int]$DelayMs = 15) {",
        "    for ($i = 0; $i -lt $Attempts; $i++) {",
        "        try {",
        "            return [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)",
        "        } catch {",
        "            if ($i -ge ($Attempts - 1)) { throw }",
        "            Start-Sleep -Milliseconds $DelayMs",
        "        }",
        "    }",
        "    return ''",
        "}",
        "",
        "function Write-WorkerError([string]$Message) {",
        "    try {",
        "        $stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'",
        "        Safe-WriteAllText -Path $ErrPath -Content ($stamp + ' | ' + $Message)",
        "    } catch {",
        "    }",
        "}",
        "",
        "function Invoke-OCR([int]$X1, [int]$Y1, [int]$X2, [int]$Y2) {",
        "    $sw = [System.Diagnostics.Stopwatch]::StartNew()",
        "    $bmp = $null",
        "    $gfx = $null",
        "    $stream = $null",
        "    $decoder = $null",
        "    $softwareBitmap = $null",
        "    $ocrResult = $null",
        "    $tmpPng = $null",
        "    try {",
        "        $left = [Math]::Min($X1, $X2)",
        "        $top = [Math]::Min($Y1, $Y2)",
        "        $width = [Math]::Max(1, [Math]::Abs($X2 - $X1))",
        "        $height = [Math]::Max(1, [Math]::Abs($Y2 - $Y1))",
        "",
        "        $bmp = New-Object System.Drawing.Bitmap($width, $height)",
        "        $gfx = [System.Drawing.Graphics]::FromImage($bmp)",
        "        $gfx.CopyFromScreen($left, $top, 0, 0, $bmp.Size)",
        "",
        "        $tmpPng = Join-Path ([IO.Path]::GetTempPath()) ('ocr_worker_' + [Guid]::NewGuid().ToString() + '.png')",
        "        $bmp.Save($tmpPng, [System.Drawing.Imaging.ImageFormat]::Png)",
        "",
        "        $file = Await-WinRT ([Windows.Storage.StorageFile]::GetFileFromPathAsync($tmpPng)) ([Windows.Storage.StorageFile])",
        "        $stream = Await-WinRT ($file.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])",
        "        $decoder = Await-WinRT ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder])",
        "        $softwareBitmap = Await-WinRT ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])",
        "",
        "        $engine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()",
        "        if ($null -eq $engine) {",
        "            return @{ ok = 1; text = ''; err = ''; ms = [int]$sw.ElapsedMilliseconds }",
        "        }",
        "",
        "        $ocrResult = Await-WinRT ($engine.RecognizeAsync($softwareBitmap)) ([Windows.Media.Ocr.OcrResult])",
        "        return @{ ok = 1; text = $ocrResult.Text; err = ''; ms = [int]$sw.ElapsedMilliseconds }",
        "    } catch {",
        "        return @{ ok = 0; text = ''; err = ($_ | Out-String); ms = [int]$sw.ElapsedMilliseconds }",
        "    } finally {",
        "        if ($ocrResult -and $ocrResult -is [System.IDisposable]) { $ocrResult.Dispose() }",
        "        if ($softwareBitmap -and $softwareBitmap -is [System.IDisposable]) { $softwareBitmap.Dispose() }",
        "        if ($decoder -and $decoder -is [System.IDisposable]) { $decoder.Dispose() }",
        "        if ($stream) { $stream.Dispose() }",
        "        if ($gfx) { $gfx.Dispose() }",
        "        if ($bmp) { $bmp.Dispose() }",
        "        if ($tmpPng -and (Test-Path $tmpPng)) {",
        "            Remove-Item $tmpPng -Force -ErrorAction SilentlyContinue",
        "        }",
        "    }",
        "}",
        "",
        "Add-Type -AssemblyName System.Drawing | Out-Null",
        "Add-Type -AssemblyName System.Runtime.WindowsRuntime | Out-Null",
        "[void][Windows.Storage.StorageFile, Windows, ContentType=WindowsRuntime]",
        "[void][Windows.Storage.Streams.IRandomAccessStream, Windows, ContentType=WindowsRuntime]",
        "[void][Windows.Graphics.Imaging.BitmapDecoder, Windows, ContentType=WindowsRuntime]",
        "[void][Windows.Graphics.Imaging.SoftwareBitmap, Windows, ContentType=WindowsRuntime]",
        "[void][Windows.Media.Ocr.OcrEngine, Windows, ContentType=WindowsRuntime]",
        "[void][Windows.Media.Ocr.OcrResult, Windows, ContentType=WindowsRuntime]",
        "",
        "if (Test-Path $StopPath) { Remove-Item $StopPath -Force -ErrorAction SilentlyContinue }",
        "if (!(Test-Path $ReqPath)) { Safe-WriteAllText -Path $ReqPath -Content '' }",
        "Safe-WriteAllText -Path $OutPath -Content ''",
        "Safe-WriteAllText -Path $ErrPath -Content ''",
        "Safe-WriteAllText -Path $RespMetaPath -Content '0|ready|0'",
        "",
        "$lastReqId = 0",
        "$nextHeartbeat = [Environment]::TickCount64",
        "",
        "while ($true) {",
        "    try {",
        "        if (Test-Path $StopPath) { break }",
        "",
        "        $nowTick = [Environment]::TickCount64",
        "        if ($nowTick -ge $nextHeartbeat) {",
        "            Touch-Heartbeat",
        "            $nextHeartbeat = $nowTick + 1000",
        "        }",
        "",
        "        if (Test-Path $ReqPath) {",
        "            $raw = (Safe-ReadAllText -Path $ReqPath).Trim()",
        "            if ($raw.Length -gt 0 -and [int][char]$raw[0] -eq 65279) { $raw = $raw.Substring(1) }",
        "            if ($raw -ne '') {",
        "                $parts = $raw.Split('|')",
        "                if ($parts.Count -ge 5) {",
        "                    $reqId = [int64]$parts[0]",
        "                    if ($reqId -gt $lastReqId) {",
        "                        $lastReqId = $reqId",
        "                        $x1 = [int]$parts[1]",
        "                        $y1 = [int]$parts[2]",
        "                        $x2 = [int]$parts[3]",
        "                        $y2 = [int]$parts[4]",
        "",
        "                        $result = Invoke-OCR -X1 $x1 -Y1 $y1 -X2 $x2 -Y2 $y2",
        "                        Safe-WriteAllText -Path $OutPath -Content $result.text",
        "                        Safe-WriteAllText -Path $ErrPath -Content $result.err",
        "                        if ($result.ok -eq 1) { $status = 'ok' } else { $status = 'err' }",
        "                        Safe-WriteAllText -Path $RespMetaPath -Content ('{0}|{1}|{2}' -f $reqId, $status, $result.ms)",
        "                    }",
        "                }",
        "            }",
        "        }",
        "    } catch {",
        "        Write-WorkerError ('worker loop exception: ' + ($_ | Out-String))",
        "        Start-Sleep -Milliseconds 250",
        "    }",
        "",
        "    Start-Sleep -Milliseconds $PollMs",
        "}",
        "",
        "Touch-Heartbeat"
    ]

    workerCode := ""
    for _, ln in workerLines
        workerCode .= ln "`r`n"

    try {
        f := FileOpen(OCR_WorkerScriptPath, "w", "UTF-8")
        f.Write(workerCode)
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
