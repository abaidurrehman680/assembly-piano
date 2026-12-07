@echo off
cd /d "%~dp0"
title Assembly Piano
if not exist piano.exe (
  echo Building...
  call build.bat
)
if not exist piano.exe (
  pause
  exit /b 1
)
echo Starting Assembly Piano...
echo Keys: z x c v b n m  q w e r t y u  i o p [ ]
echo Black: s d g h j  2 3 5 6 7  9 0 =
echo Space=pedal  ESC=quit
echo.
piano.exe
if errorlevel 1 pause
