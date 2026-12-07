#make_COM#
#start=Speaker.exe#

; ============================================================
;  8086 PIANO for EMU8086 — soft sine tones via Virtual Speaker
;
;  1) RUN / Emulate
;  2) Keep "Virtual Speaker" window open
;  3) Click the black "emulator screen" so it has keyboard focus
;  4) Press keys
;
;  Keys: A S D F G H J K   /   W E T Y U
;        P = demo    ESC = quit
; ============================================================

org 100h

start:
    mov ax, 0003h
    int 10h
    call flush_keys

    ; clear any stuck speaker command
    mov dx, 110h
    mov al, 0
    out dx, al

    lea dx, banner
    mov ah, 09h
    int 21h

    call draw_keys
    call show_ready
    ; no auto-demo — starts stuck waiting on speaker otherwise

main:
    ; non-blocking key check so UI stays alive
    mov ah, 01h
    int 16h
    jz  main_idle          ; no key — small pause then loop

    mov ah, 00h
    int 16h                ; read key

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
    mov bx, [si+3]          ; frequency Hz
    mov cx, 400             ; duration ms
    call play_note
    call show_ready
    jmp main

unknown:
    lea dx, msg_bad
    mov ah, 09h
    int 21h
    call show_ready
    jmp main

do_demo:
    call play_demo
    call show_ready
    jmp main

main_idle:
    ; short yield so Virtual Speaker can run
    mov cx, 2000h
mi1: loop mi1
    jmp main

exit:
    mov dx, 110h
    mov al, 0
    out dx, al
    call flush_keys
    lea dx, msg_bye
    mov ah, 09h
    int 21h
    mov ah, 4Ch
    int 21h

; ============================================================
; play_note — fire-and-forget (NO wait). Otherwise EMU8086
; freezes in wait loops and keyboard stops working.
; BX = freq Hz, CX = duration ms
; ============================================================
play_note:
    push ax
    push bx
    push cx
    push dx

    ; freq
    mov dx, 111h
    mov ax, bx
    out dx, al
    mov dx, 112h
    mov al, ah
    out dx, al

    ; duration
    mov dx, 113h
    mov ax, cx
    out dx, al
    mov dx, 114h
    mov al, ah
    out dx, al

    ; trigger play
    mov dx, 110h
    mov al, 1
    out dx, al

    ; tiny pause so IO file flush can happen — do NOT wait for done
    mov cx, 3000h
pn1: loop pn1

    pop dx
    pop cx
    pop bx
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
    push dx
    ; ~gap between demo notes (no speaker wait)
    mov dx, 12
gd0: mov cx, 0FFFFh
gd1: loop gd1
    dec dx
    jnz gd0
    pop dx
    pop cx
    ret

play_demo:
    push ax
    push bx
    push cx
    push si
    lea dx, msg_demo
    mov ah, 09h
    int 21h
    lea si, demo_tab
pd1:
    mov bx, [si]
    cmp bx, 0
    je  pd_done
    mov cx, 320
    call play_note
    call gap_demo
    add si, 2
    jmp pd1
pd_done:
    pop si
    pop cx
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
        db 'Sound: soft sine tones (Virtual Speaker)',13,10
        db 'CLICK the black emulator screen, then type',13,10
        db '======================================',13,10,13,10,'$'

row_black db '     [W] [E]      [T] [Y] [U]',13,10,'$'
row_white db '   [A] [S] [D] [F] [G] [H] [J] [K]',13,10,'$'
row_help  db 13,10
          db '  A=C4  S=D  D=E  F=F  G=G  H=A  J=B  K=C5',13,10
          db '  W=C#  E=D#       T=F# Y=G# U=A#',13,10
          db '  P=demo   ESC=quit',13,10,13,10,'$'

msg_demo  db 13,10,'  Demo scale...',13,10,'$'
msg_play  db '  Playing key $'
msg_is    db ' = note $'
msg_clr   db '          ',13,10,'$'
msg_ready db '  Ready - click this screen, then press keys...   ',13,10,'$'
msg_bad   db '  (unknown key)',13,10,'$'
msg_bye   db 13,10,'  Bye!',13,10,'$'

; key, name0, name1, frequency_Hz
note_tab:
    db 'A','C',' '
    dw 262
    db 'W','C','#'
    dw 277
    db 'S','D',' '
    dw 294
    db 'E','D','#'
    dw 311
    db 'D','E',' '
    dw 330
    db 'F','F',' '
    dw 349
    db 'T','F','#'
    dw 370
    db 'G','G',' '
    dw 392
    db 'Y','G','#'
    dw 415
    db 'H','A',' '
    dw 440
    db 'U','A','#'
    dw 466
    db 'J','B',' '
    dw 494
    db 'K','C','5'
    dw 523
    db 0,0,0
    dw 0

demo_tab:
    dw 262,294,330,349,392,440,494,523,0
