@echo off
cd /d "%~dp0"
title Terminal Piano Launcher

where gcc >nul 2>&1
if errorlevel 1 (
  if exist C:\mingw64\bin\gcc.exe set "PATH=C:\mingw64\bin;%PATH%"
)

if not exist terminal_piano.exe (
  echo Building terminal_piano.exe ...
  gcc -O2 -o terminal_piano.exe terminal_piano.c -lwinmm
  if errorlevel 1 (
    echo Build failed.
    pause
    exit /b 1
  )
)

echo Starting Terminal Piano in its own window...
echo Click that window, then press A S D F G H J K / W E T Y U
echo ESC = quit
echo.
start "Terminal Piano" "%SystemRoot%\System32\conhost.exe" -- "%~dp0terminal_piano.exe"
exit /b 0
