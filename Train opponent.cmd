@echo off
setlocal
cd /d "%~dp0"
title Inkstrike - Train opponent
echo Training against the CPU for 300 rounds. This writes build\policy.json.
echo The original model stays inside the game.
if not exist "build" mkdir "build"
python game\ml\train.py --episodes 300 --seed %RANDOM% --model build\policy.json
if errorlevel 1 (
    echo Training failed. See game\ml\README.md for setup instructions.
    pause
    exit /b 1
)
echo.
echo Open build\Inkstrike.exe and press V to watch your new model.
echo If the game is already open, restart it to reload the file.
pause
