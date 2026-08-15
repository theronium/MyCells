@echo off
setlocal enabledelayedexpansion

set "SOURCE_DIR=%~dp0custom\events"
set "CHARACTERS_DIR=%~dp0custom\characters"
set "USER_DATA_DIR=%APPDATA%\Godot\app_userdata\MyCells Godot Experiment"
set "TARGET_DIALOGUE_DIR=%USER_DATA_DIR%\custom_dialogue"
set "TARGET_IMAGES_DIR=%USER_DATA_DIR%\custom_images"
set "TARGET_PORTRAITS_DIR=%TARGET_DIALOGUE_DIR%\portraits"

if not exist "%SOURCE_DIR%" (
    echo No custom events folder found: %SOURCE_DIR%
    pause
    exit /b 1
)

if not exist "%TARGET_DIALOGUE_DIR%" mkdir "%TARGET_DIALOGUE_DIR%"
if not exist "%TARGET_IMAGES_DIR%" mkdir "%TARGET_IMAGES_DIR%"

set APPLIED=0

for /d %%D in ("%SOURCE_DIR%\*") do (
    set "FOLDER_NAME=%%~nxD"
    set "IS_SAMPLE=0"
    if /i "!FOLDER_NAME:~-7!"=="_sample" set "IS_SAMPLE=1"
    if "!IS_SAMPLE!"=="0" (
        set "APPLIED_THIS=0"
        if exist "%%D\dialogue.txt" (
            copy /y "%%D\dialogue.txt" "%TARGET_DIALOGUE_DIR%\!FOLDER_NAME!.txt" >nul
            set "APPLIED_THIS=1"
        )
        for %%E in (webp png jpg jpeg) do (
            if exist "%%D\image.%%E" (
                copy /y "%%D\image.%%E" "%TARGET_IMAGES_DIR%\!FOLDER_NAME!.%%E" >nul
                set "APPLIED_THIS=1"
            )
        )
        if "!APPLIED_THIS!"=="1" (
            echo Applied: !FOLDER_NAME!
            set /a APPLIED+=1
        )
    )
)

if exist "%CHARACTERS_DIR%" (
    if exist "%CHARACTERS_DIR%\speakers.txt" (
        copy /y "%CHARACTERS_DIR%\speakers.txt" "%TARGET_DIALOGUE_DIR%\_custom_characters.txt" >nul
        echo Applied: custom characters - speakers.txt
        set /a APPLIED+=1
    )
    if exist "%CHARACTERS_DIR%\portraits" (
        if not exist "%TARGET_PORTRAITS_DIR%" mkdir "%TARGET_PORTRAITS_DIR%"
        copy /y "%CHARACTERS_DIR%\portraits\*" "%TARGET_PORTRAITS_DIR%\" >nul
        echo Applied: custom character portraits
    )
)

echo.
echo Done. Applied %APPLIED% custom event folder(s).
echo Restart the game for changes to take effect.
echo (To revert, use clear_custom_events.bat.)
pause
