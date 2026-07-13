@echo off
setlocal

set "GODOT_EXE=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7-stable_win64.exe"
set "LOG_FILE=%~dp0run.log"

if not exist "%GODOT_EXE%" (
    echo Godot executable not found: %GODOT_EXE% > "%LOG_FILE%"
    echo Reinstall with: winget install --id GodotEngine.GodotEngine >> "%LOG_FILE%"
    exit /b 1
)

start "" "%GODOT_EXE%" --path "%~dp0." > "%LOG_FILE%" 2>&1
