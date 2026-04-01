# ==============================================================================
# AHK2Exe Compilation Script for Vroozes Sols Tools
# ==============================================================================
# Usage: ./Build.ps1
# Output: build\Sols Macro.exe plus editable config templates
# ==============================================================================

param(
    [ValidateSet("32", "64")] 
    [string]$BitVersion = "32",
    
    [switch]$OpenAfter = $false,
    [switch]$IncludeExampleIni = $false
)

# Find AHK2Exe installation (fixed paths first, then recursive fallback)
$AHK2Exe = $null
if ($env:AHK2EXE_PATH -and (Test-Path $env:AHK2EXE_PATH)) {
    $AHK2Exe = $env:AHK2EXE_PATH
}

$AHK2ExePaths = @(
    "C:\Program Files\AutoHotkey\Compiler\Ahk2Exe.exe",
    "C:\Program Files\AutoHotkey\v2\Compiler\Ahk2Exe.exe",
    "C:\Program Files (x86)\AutoHotkey\v2\Compiler\Ahk2Exe.exe"
)

if (!$AHK2Exe) {
    $AHK2Exe = $AHK2ExePaths | Where-Object { Test-Path $_ } | Select-Object -First 1
}

if (!$AHK2Exe) {
    $roots = @(
        "C:\Program Files\AutoHotkey",
        "C:\Program Files (x86)\AutoHotkey",
        "$env:LOCALAPPDATA\Programs\AutoHotkey"
    )
    foreach ($root in $roots) {
        if (Test-Path $root) {
            $found = Get-ChildItem -Path $root -Recurse -File -Filter "Ahk2Exe.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($found) {
                $AHK2Exe = $found.FullName
                break
            }
        }
    }
}

if (!$AHK2Exe) {
    Write-Host "ERROR: AHK2Exe not found. Install AutoHotkey v2.0+" -ForegroundColor Red
    exit 1
}

# Setup paths
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SourceAhk = "$ScriptDir\Vroozes Sols Tools.ahk"
$BuildDir = "$ScriptDir\build"
$OutputExe = "$BuildDir\Sols Macro.exe"
$SettingsIni = "$ScriptDir\settings.ini"
$SettingsExampleIni = "$ScriptDir\settings.example.ini"
$SettingsExampleOut = "$BuildDir\settings.example.ini"
$EventEggsIni = "$ScriptDir\event_eggs.ini"
$EventBiomesIni = "$ScriptDir\event_biomes.ini"
$EventEggsOut = "$BuildDir\event_eggs.ini"
$EventBiomesOut = "$BuildDir\event_biomes.ini"
$IconFile = "$ScriptDir\assets\solsrng.ico"
$FontFile = "$ScriptDir\assets\fa7-s900.otf"
$PngFile = "$ScriptDir\assets\solsrng.png"

if (!(Test-Path $BuildDir)) {
    New-Item -ItemType Directory -Path $BuildDir | Out-Null
}

# Validate source files exist
$missingFiles = @()
if (!(Test-Path $SourceAhk)) { $missingFiles += "Source AHK file" }
if (!(Test-Path $IconFile)) { $missingFiles += "Icon file" }
if (!(Test-Path $FontFile)) { $missingFiles += "Font file" }
if (!(Test-Path $PngFile)) { $missingFiles += "PNG file" }

if ($missingFiles.Count -gt 0) {
    Write-Host "ERROR: Missing files:`n  - $(($missingFiles) -join "`n  - ")" -ForegroundColor Red
    exit 1
}

Write-Host "================================================" -ForegroundColor Cyan
Write-Host "Building: Sols Macro ($($BitVersion)-bit)" -ForegroundColor Green
Write-Host "================================================" -ForegroundColor Cyan

# Find AutoHotkey v2 base executable
$AutoHotkey2Base = $null
if ($env:AHK_BASE_PATH -and (Test-Path $env:AHK_BASE_PATH)) {
    $AutoHotkey2Base = $env:AHK_BASE_PATH
}

$AutoHotkey2Paths = @(
    "C:\Program Files\AutoHotkey\AutoHotkey.exe",
    "C:\Program Files\AutoHotkey\v2\AutoHotkey.exe",
    "C:\Program Files (x86)\AutoHotkey\v2\AutoHotkey.exe"
)

if (!$AutoHotkey2Base) {
    $AutoHotkey2Base = $AutoHotkey2Paths | Where-Object { Test-Path $_ } | Select-Object -First 1
}

if (!$AutoHotkey2Base) {
    $roots = @(
        "C:\Program Files\AutoHotkey",
        "C:\Program Files (x86)\AutoHotkey",
        "$env:LOCALAPPDATA\Programs\AutoHotkey"
    )
    foreach ($root in $roots) {
        if (Test-Path $root) {
            $found = Get-ChildItem -Path $root -Recurse -File -Filter "AutoHotkey*.exe" -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -notmatch "WindowSpy|UX|Dash|installer|uninstall" } |
                Select-Object -First 1
            if ($found) {
                $AutoHotkey2Base = $found.FullName
                break
            }
        }
    }
}

if (!$AutoHotkey2Base) {
    Write-Host "ERROR: AutoHotkey v2 executable not found" -ForegroundColor Red
    exit 1
}

Write-Host "  Base: $AutoHotkey2Base" -ForegroundColor Yellow

# Build arguments for AHK2Exe
$compileParams = @(
    "/in", $SourceAhk,
    "/out", $OutputExe,
    "/icon", $IconFile,
    "/base", $AutoHotkey2Base
)

Write-Host "`nParameters:`n  - Icon: $($IconFile)`n  - Resources: Embedded via AHK directives" -ForegroundColor Yellow

# Run AHK2Exe and capture output
Write-Host "`nCompiling..." -ForegroundColor Cyan
$result = & cmd /c "`"$AHK2Exe`" /in `"$SourceAhk`" /out `"$OutputExe`" /icon `"$IconFile`" /base `"$AutoHotkey2Base`"" 2>&1
$lastCode = $LASTEXITCODE

# Display output if there's any
if ($result) {
    Write-Host "`n$result" -ForegroundColor Yellow
}

# Check result
if ($lastCode -eq 0 -and (Test-Path $OutputExe)) {
    if (Test-Path $EventEggsIni) {
        Copy-Item -Path $EventEggsIni -Destination $EventEggsOut -Force
    }
    if (Test-Path $EventBiomesIni) {
        Copy-Item -Path $EventBiomesIni -Destination $EventBiomesOut -Force
    }
    if (Test-Path $SettingsExampleIni) {
        Copy-Item -Path $SettingsExampleIni -Destination $SettingsExampleOut -Force
    } elseif ($IncludeExampleIni -and (Test-Path $SettingsIni)) {
        Copy-Item -Path $SettingsIni -Destination $SettingsExampleOut -Force
    }

    $exeSize = (Get-Item $OutputExe).Length / 1MB
    Write-Host "`n[SUCCESS] Build complete!" -ForegroundColor Green
    Write-Host "  Output: $OutputExe" -ForegroundColor Green
    Write-Host "  Size: $([math]::Round($exeSize, 2)) MB" -ForegroundColor Green
    if (Test-Path $SettingsExampleOut) {
        Write-Host "  Example INI: $SettingsExampleOut" -ForegroundColor Green
    }
    if (Test-Path $EventEggsOut) {
        Write-Host "  Event Eggs: $EventEggsOut" -ForegroundColor Green
    }
    if (Test-Path $EventBiomesOut) {
        Write-Host "  Event Biomes: $EventBiomesOut" -ForegroundColor Green
    }
    
    if ($OpenAfter) {
        Write-Host "`nLaunching..." -ForegroundColor Cyan
        & $OutputExe
    }
} else {
    Write-Host "`n[FAILED] Build failed!" -ForegroundColor Red
    Write-Host "Exit Code: $lastCode" -ForegroundColor Red
    Write-Host "`nCheck the output above for details." -ForegroundColor Yellow
    Read-Host "Press Enter to exit"
    exit 1
}
