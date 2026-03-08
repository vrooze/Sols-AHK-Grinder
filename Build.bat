@echo off
REM ==============================================================================
REM Quick Build Wrapper for Vroozes Sols Tools
REM ==============================================================================
REM Double-click this file to build the EXE (32-bit default)
REM Or run: Build.bat 64 to build 64-bit version
REM ==============================================================================

setlocal enabledelayedexpansion

set BITVERSION=32
if not "%1"=="" set BITVERSION=%1

echo.
echo ================================================
echo Building Vroozes Sols Tools Macro (%BITVERSION%-bit)
echo ================================================
echo.

REM Run PowerShell with output buffering disabled
powershell -NoProfile -ExecutionPolicy Bypass -Command "& {& '%~dp0Build.ps1' -BitVersion %BITVERSION%; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }}"

if errorlevel 1 (
    echo.
    echo Build failed! Check the errors above.
    pause
    exit /b 1
)

echo.
echo Build complete! See the build\ folder for EXE.
echo settings.ini is not copied by default (prevents overwriting runtime config).
echo.
pause
