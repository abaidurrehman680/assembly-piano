#!/bin/bash
cd "$(dirname "$0")"
clear
if [[ ! -x ./piano ]]; then
  echo "Building piano..."
  clang -o piano macos/piano_macos.s -framework AudioToolbox -framework CoreGraphics || {
    echo "Build failed. Xcode Command Line Tools chahiye."
    read -r -p "Enter dabao..."
    exit 1
  }
fi
echo "Assembly Piano starting..."
echo "Tip: pehli baar Accessibility permission maange to allow kar dena."
echo
exec ./piano
