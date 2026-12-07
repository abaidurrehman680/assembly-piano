@echo off
setlocal
cd /d "%~dp0"

where nasm >nul 2>&1
if errorlevel 1 (
  echo [!] NASM nahi mila. Install: https://www.nasm.us/  ya  winget install NASM.NASM
  pause
  exit /b 1
)

where gcc >nul 2>&1
if errorlevel 1 (
  echo [!] MinGW gcc nahi mila. Install: winget install mingw
  pause
  exit /b 1
)

echo [*] Assembling...
nasm -f win64 piano_windows.asm -o piano_windows.obj
if errorlevel 1 (
  echo [!] Assemble fail
  pause
  exit /b 1
)

echo [*] Linking piano.exe ...
gcc -o piano.exe piano_windows.obj -lwinmm
if errorlevel 1 (
  echo [!] Link fail
  pause
  exit /b 1
)

echo [OK] piano.exe ready!
echo     Ab "Play Piano.bat" chalao.
endlocal
