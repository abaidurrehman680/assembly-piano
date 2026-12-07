#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

echo "[Mac] building ARM64 piano..."
clang -o piano macos/piano_macos.s -framework AudioToolbox -framework CoreGraphics
chmod +x piano "Play Piano.command"
echo "[Mac] ./piano ready"

if command -v nasm >/dev/null 2>&1; then
  echo "[Win] assembling..."
  nasm -f win64 windows/piano_windows.asm -o /tmp/piano_windows.obj
  LINK=""
  if command -v x86_64-w64-mingw32-gcc >/dev/null 2>&1; then
    LINK=x86_64-w64-mingw32-gcc
  elif [[ -x /tmp/llvm-mingw-ucrt/bin/x86_64-w64-mingw32-gcc ]]; then
    LINK=/tmp/llvm-mingw-ucrt/bin/x86_64-w64-mingw32-gcc
  fi
  if [[ -n "$LINK" ]]; then
    "$LINK" -o windows/piano.exe /tmp/piano_windows.obj -lwinmm
    echo "[Win] windows/piano.exe ready"
  else
    echo "[Win] object assembled; link on Windows with: windows\\build.bat"
  fi
fi

echo
echo "Play on Mac:  double-click \"Play Piano.command\"  or  ./piano"
echo "Play on Win:  copy windows/piano.exe then run it (or build.bat there)"
