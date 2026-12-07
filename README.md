# Assembly Piano

Pure assembly language piano with real sound.

- **Mac (Apple Silicon):** `macos/piano_macos.s` → ARM64 + AudioQueue
- **Windows (x64):** `windows/piano_windows.asm` → NASM + waveOut

## Mac — play now

1. Double-click **Play Piano.command**
2. Or in Terminal:

```bash
./build.sh
./piano
```

If keys don't light while held, allow **Accessibility** for Terminal / Cursor in System Settings.

## Windows — play (real sound)

Copy the whole `windows` folder to a Windows PC and double-click **Play Piano.bat**.

Already includes `piano.exe` (64-bit, waveOut sound).

Rebuild (optional, needs NASM + MinGW):

```bat
cd windows
build.bat
Play Piano.bat
```

## EMU8086 lab (8086 only)

Use `8086/piano.asm` inside EMU8086 — that is separate from the Windows app.

## How to play

Classic layout: **base** = white keys, **upar** = black keys (row above).

| Keys | Notes |
|------|--------|
| `z x c v b n m` | C3–B3 white (base) |
| `a s d f g h j` | C4–B4 white (base) |
| `k i o [ ]` | C5–G5 white (base) |
| `2 3` `5 6 7` | black keys low (upar) |
| `w e` `t y u` | black keys mid (upar) |
| `9 0` `=` | black keys high (upar) |
| **Space** | sustain pedal |
| **ESC** | quit |

Hold a key = note sustains. Release = soft fade. Space = pedal stays up.

## Sound engine

Karplus–Strong string synthesis in assembly:

- multi-harmonic hammer excitation
- soft attack window
- 12-voice polyphony
- damper + sustain pedal
- soft clipping + tone filters
