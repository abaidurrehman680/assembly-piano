#make_COM#

; ============================================================
;  8086 PIANO for EMU8086
;
;  SOUND (no Virtual Devices needed):
;    Uses BIOS ASCII 7 system beep — EMU8086 always plays this
;    when BEEP=true (default). Distinct notes = different
;    double-beep timing (gap = musical period) + on-screen note.
;
;    If Virtual Devices -> PC Speaker is open, real square-wave
;    pitches also play via ports 42h/43h/61h (bonus).
;
;  RUN:  Open -> Emulate -> Run
;  Keys: A S D F G H J K   /   W E T Y U
;        P = demo    ESC = quit
; ============================================================

org 100h

start:
    mov ax, 0003h
    int 10h
    call speaker_off
    call flush_keys

    lea dx, banner
    mov ah, 09h
    int 21h

    call draw_keys
    call play_demo
    call show_ready

main:
    call flush_keys

    mov ah, 00h
    int 16h

    cmp al, 27
    je  exit
    cmp al, 'p'
    je  do_demo
    cmp al, 'P'
    je  do_demo

    cmp al, 'a'
    jb  have_key
    cmp al, 'z'
    ja  have_key
    sub al, 32

have_key:
    lea si, note_tab
find:
    mov bl, [si]
    cmp bl, 0
    je  unknown
    cmp al, bl
    je  found
    add si, 5
    jmp find

found:
    push si
    call show_playing
    pop si
    mov bx, [si+3]          ; divisor (also used as timing id)
    call play_tone
    call show_ready
    jmp main

unknown:
    lea dx, msg_bad
    mov ah, 09h
    int 21h
    jmp main

do_demo:
    call play_demo
    call show_ready
    jmp main

exit:
    call speaker_off
    call flush_keys
    lea dx, msg_bye
    mov ah, 09h
    int 21h
    mov ah, 4Ch
    int 21h

; ============================================================
; play_tone  BX = PIT divisor (1193180/Hz)
;  1) System beep pattern (ALWAYS works in EMU8086 default)
;  2) PC speaker square wave (if Virtual Speaker is open)
; ============================================================
play_tone:
    push ax
    push bx
    push cx
    push dx

    ; --- A) always-on path: BIOS teletype BEL ---
    call tone_sysbeep

    ; --- B) hardware path: real pitch if speaker device exists ---
    call tone_pcspeaker

    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ------------------------------------------------------------
; System beep: 2 BEL clicks, gap depends on BX (lower note = longer gap)
; This is what EMU8086 plays WITHOUT Virtual Devices.
; ------------------------------------------------------------
tone_sysbeep:
    push ax
    push bx
    push cx
    push dx

    call bell                ; first click

    ; gap ~ proportional to divisor (musical period cue)
    ; scale: CX loops = BX (clamped)
    mov cx, bx
    cmp cx, 1000
    jae sy_ok
    mov cx, 1000
sy_ok:
    cmp cx, 5000
    jbe sy_d1
    mov cx, 5000
sy_d1:
    ; stretch a bit
    push cx
sy_d2:
    push cx
    mov cx, 80
sy_d3:
    loop sy_d3
    pop cx
    loop sy_d2
    pop cx

    call bell                ; second click (gap = pitch cue)

    ; short tail so notes don't smear
    mov cx, 2000
sy_tail:
    loop sy_tail

    pop dx
    pop cx
    pop bx
    pop ax
    ret

; single ASCII-7 beep via BIOS (EMU8086 BEEP=true)
bell:
    push ax
    push bx
    mov ah, 0Eh
    mov al, 07h
    mov bh, 0
    int 10h
    pop bx
    pop ax
    ret

; ------------------------------------------------------------
; Classic PC speaker (bonus when Virtual Speaker is open)
; Busy-loop delay only — no INT 15h
; ------------------------------------------------------------
tone_pcspeaker:
    push ax
    push bx
    push cx
    push dx

    call speaker_off

    mov al, 0B6h
    out 43h, al
    mov ax, bx
    out 42h, al
    mov al, ah
    out 42h, al

    in  al, 61h
    or  al, 03h
    out 61h, al

    mov dx, 10
ps1: mov cx, 0FFFFh
ps2: loop ps2
    dec dx
    jnz ps1

    call speaker_off

    pop dx
    pop cx
    pop bx
    pop ax
    ret

speaker_off:
    push ax
    in  al, 61h
    and al, 0FCh
    out 61h, al
    pop ax
    ret

; ============================================================
flush_keys:
    push ax
fk1:
    mov ah, 01h
    int 16h
    jz  fk_done
    mov ah, 00h
    int 16h
    jmp fk1
fk_done:
    pop ax
    ret

gap_demo:
    push cx
    mov cx, 6000h
gd1: loop gd1
    pop cx
    ret

play_demo:
    push ax
    push bx
    push si
    lea dx, msg_demo
    mov ah, 09h
    int 21h
    lea si, demo_tab
pd1:
    mov bx, [si]
    cmp bx, 0
    je  pd_done
    call play_tone
    call gap_demo
    add si, 2
    jmp pd1
pd_done:
    pop si
    pop bx
    pop ax
    ret

show_playing:
    push ax
    push dx
    mov ah, 02h
    mov bh, 0
    mov dh, 16
    mov dl, 0
    int 10h
    lea dx, msg_play
    mov ah, 09h
    int 21h
    mov dl, [si]
    mov ah, 02h
    int 21h
    lea dx, msg_is
    mov ah, 09h
    int 21h
    mov dl, [si+1]
    mov ah, 02h
    int 21h
    mov dl, [si+2]
    mov ah, 02h
    int 21h
    lea dx, msg_clr
    mov ah, 09h
    int 21h
    pop dx
    pop ax
    ret

show_ready:
    push ax
    push dx
    mov ah, 02h
    mov bh, 0
    mov dh, 16
    mov dl, 0
    int 10h
    lea dx, msg_ready
    mov ah, 09h
    int 21h
    pop dx
    pop ax
    ret

draw_keys:
    push ax
    push dx
    lea dx, row_black
    mov ah, 09h
    int 21h
    lea dx, row_white
    mov ah, 09h
    int 21h
    lea dx, row_help
    mov ah, 09h
    int 21h
    pop dx
    pop ax
    ret

; ===================== DATA =====================
banner  db 13,10
        db '======== 8086 PIANO (EMU8086) ========',13,10
        db 'Sound: system beep (no PC Speaker setup)',13,10
        db 'Each note = 2 clicks, gap = pitch',13,10
        db '======================================',13,10,13,10,'$'

row_black db '     [W] [E]      [T] [Y] [U]',13,10,'$'
row_white db '   [A] [S] [D] [F] [G] [H] [J] [K]',13,10,'$'
row_help  db 13,10
          db '  A=C  S=D  D=E  F=F  G=G  H=A  J=B  K=C5',13,10
          db '  W=C# E=D#       T=F# Y=G# U=A#',13,10
          db '  P=demo   ESC=quit',13,10,13,10,'$'

msg_demo  db 13,10,'  Demo scale...',13,10,'$'
msg_play  db '  Playing key $'
msg_is    db ' = note $'
msg_clr   db '          ',13,10,'$'
msg_ready db '  Ready - press a piano key...                    ',13,10,'$'
msg_bad   db '  (unknown key)',13,10,'$'
msg_bye   db 13,10,'  Bye!',13,10,'$'

; key, name0, name1, divisor
note_tab:
    db 'A','C',' '
    dw 4560
    db 'W','C','#'
    dw 4304
    db 'S','D',' '
    dw 4063
    db 'E','D','#'
    dw 3835
    db 'D','E',' '
    dw 3619
    db 'F','F',' '
    dw 3416
    db 'T','F','#'
    dw 3225
    db 'G','G',' '
    dw 3044
    db 'Y','G','#'
    dw 2873
    db 'H','A',' '
    dw 2712
    db 'U','A','#'
    dw 2559
    db 'J','B',' '
    dw 2416
    db 'K','C','5'
    dw 2280
    db 0,0,0
    dw 0

demo_tab:
    dw 4560,4063,3619,3416,3044,2712,2416,2280,0
