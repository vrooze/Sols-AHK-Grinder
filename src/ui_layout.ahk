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
OptGui.Add("GroupBox", "x10 y515 w340 h135", "Chat Monitor (OCR - TESTING)")
OptGui.SetFont("s12", FontName)
GUI_Ctrl.ChatEye := OptGui.Add("Text", "x275 y540 w25 h22 +Center +BackgroundTrans c666666", ICON_EYE_CLOSED)
GUI_Ctrl.ChatEye.OnEvent("Click", (*) => ToggleChatBoxOverlay())
OptGui.Add("Text", "x310 y540 w25 h22 +Center +BackgroundTrans cRed", ICON_TRASH).OnEvent("Click", (*) => ClearChatBox())
OptGui.SetFont("s8 w400", "Segoe UI")
OptGui.Add("Button", "x25 y540 w240 h25", "Draw Chat Box").OnEvent("Click", StartDrawChatBox)
OptGui.Add("Button", "x25 y575 w310 h28", "Webhook Settings").OnEvent("Click", ShowWebhookConfig)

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
