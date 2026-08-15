@echo off
setlocal enabledelayedexpansion

set "USER_DATA_DIR=%APPDATA%\Godot\app_userdata\MyCells Godot Experiment"
set "TARGET_DIALOGUE_DIR=%USER_DATA_DIR%\custom_dialogue"
set "TARGET_IMAGES_DIR=%USER_DATA_DIR%\custom_images"
set "TARGET_PORTRAITS_DIR=%TARGET_DIALOGUE_DIR%\portraits"

if /i "%~1"=="characters" goto :clear_characters
if not "%~1"=="" goto :clear_one
goto :clear_all

:clear_one
set "EVENT_ID=%~1"
if exist "%TARGET_DIALOGUE_DIR%\%EVENT_ID%.txt" del /q "%TARGET_DIALOGUE_DIR%\%EVENT_ID%.txt"
for %%E in (webp png jpg jpeg) do (
    if exist "%TARGET_IMAGES_DIR%\%EVENT_ID%.%%E" del /q "%TARGET_IMAGES_DIR%\%EVENT_ID%.%%E"
)
echo Cleared custom event: %EVENT_ID%
echo Restart the game for changes to take effect.
pause
exit /b 0

:clear_characters
if exist "%TARGET_DIALOGUE_DIR%\_custom_characters.txt" del /q "%TARGET_DIALOGUE_DIR%\_custom_characters.txt"
if exist "%TARGET_PORTRAITS_DIR%" del /q "%TARGET_PORTRAITS_DIR%\*.*" >nul 2>nul
echo Cleared custom characters.
echo Restart the game for changes to take effect.
pause
exit /b 0

:clear_all
echo This clears ALL applied custom event dialogue and images (files
echo previously copied by apply_custom_events.bat into the game's data
echo folder). It does not touch the custom\events\ folders in this project.
echo.
echo Tip: run "clear_custom_events.bat EVENT_ID" to clear just one event,
echo      or "clear_custom_events.bat characters" to clear just custom characters.
echo.
set /p CONFIRM="Continue? [y/N] "
if /i not "%CONFIRM%"=="y" (
    echo Cancelled.
    pause
    exit /b 0
)

if exist "%TARGET_DIALOGUE_DIR%" del /q "%TARGET_DIALOGUE_DIR%\*.txt" >nul 2>nul
if exist "%TARGET_IMAGES_DIR%" (
    for %%E in (webp png jpg jpeg) do del /q "%TARGET_IMAGES_DIR%\*.%%E" >nul 2>nul
)
if exist "%TARGET_PORTRAITS_DIR%" del /q "%TARGET_PORTRAITS_DIR%\*.*" >nul 2>nul

echo.
echo Done. All custom events cleared.
echo Restart the game for changes to take effect.
pause
exit /b 0
