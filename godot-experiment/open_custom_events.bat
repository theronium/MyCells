@echo off
setlocal

set "USER_DATA_DIR=%APPDATA%\Godot\app_userdata\MyCells Godot Experiment"
set "TARGET_DIALOGUE_DIR=%USER_DATA_DIR%\custom_dialogue"
set "TARGET_IMAGES_DIR=%USER_DATA_DIR%\custom_images"

if not exist "%TARGET_DIALOGUE_DIR%" mkdir "%TARGET_DIALOGUE_DIR%"
if not exist "%TARGET_IMAGES_DIR%" mkdir "%TARGET_IMAGES_DIR%"

start "" explorer.exe "%TARGET_DIALOGUE_DIR%"
start "" explorer.exe "%TARGET_IMAGES_DIR%"
