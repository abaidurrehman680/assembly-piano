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

### Terminal piano (recommended)

Keys in a console window — soft sine tones, no EMU8086 needed:

```bat
cd windows
gcc -O2 -o terminal_piano.exe terminal_piano.c -lwinmm
terminal_piano.exe
```

Or double-click **Play Terminal Piano.bat**.

Keys: `A S D F G H J K` (white), `W E T Y U` (black), `Z…M` lower, `ESC` quit.

### Assembly piano (`piano.exe`)

Double-click **Play Piano.bat** (uses classic conhost window).

Rebuild (optional, needs NASM + MinGW):

```bat
cd windows
build.bat
Play Piano.bat
```

## EMU8086 lab (8086 only)

Real pitched notes via **Virtual Speaker** (not the old click-beep).

1. Build once (already done if `C:\EMU8086\DEVICES\Speaker.exe` exists):

```bat
gcc -O2 -o C:\EMU8086\DEVICES\Speaker.exe 8086\Speaker.c
```

2. In EMU8086: **Open** → `8086\piano.asm` → **Emulate** → **Run**
3. A **Virtual Speaker** console should open (from `#start=Speaker.exe#`). Keep it open.
4. If it does not auto-start: **Virtual Devices → Speaker**

Keys: `A S D F G H J K` (white), `W E T Y U` (black), `P` demo, `ESC` quit.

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
