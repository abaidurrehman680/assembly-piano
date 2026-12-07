@echo off
cd /d "%~dp0"
title Assembly Piano Launcher

if not exist piano.exe (
  echo Building...
  call build.bat
)
if not exist piano.exe (
  pause
  exit /b 1
)

echo Starting Assembly Piano in its own window...
echo White (base): z x c v b n m   a s d f g h j   k i o [ ]
echo Black (upar): 2 3 5 6 7   w e t y u   9 0 =
echo Space=pedal  ESC=quit
echo.
echo Alag console window khulegi — Cursor/Windows Terminal band nahi honge.
echo.

REM Classic conhost (not Windows Terminal) so other terminals stay open
start "Assembly Piano" "%SystemRoot%\System32\conhost.exe" -- "%~dp0piano.exe"
exit /b 0
