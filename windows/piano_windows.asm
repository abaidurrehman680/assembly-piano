; ============================================================
;  Assembly Piano — Windows x64
;  Real musical tones through winmm waveOut
;
;  BUILD:
;    nasm -f win64 piano_windows.asm -o piano_windows.obj
;    gcc -o piano.exe piano_windows.obj -lwinmm
;  Or double-click build.bat
;
;  Classic layout — base (white) + upar (black):
;    Black:  w e   t y u      2 3   5 6 7      9 0  =
;    White: a s d f g h j   z x c v b n m   i o p [ ]
;  Space = pedal   ESC = quit
; ============================================================

default rel
global main

extern sinf
extern waveOutOpen
extern waveOutPrepareHeader
extern waveOutUnprepareHeader
extern waveOutWrite
extern waveOutReset
extern waveOutClose
extern GetAsyncKeyState
extern Sleep
extern GetStdHandle
extern GetConsoleMode
extern SetConsoleMode
extern SetConsoleOutputCP
extern SetConsoleTitleA
extern WriteFile

%define VOICES 16

section .text

main:
    push rbp
    mov rbp, rsp
    and rsp, -16
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, 80

    call init_sine
    call init_console
    call audio_open
    test eax, eax
    jnz .fail

    lea rcx, [rel hide_cur]
    call write_cstr

.loop:
    call poll_keys
    test eax, eax
    jnz .quit
    call pump
    call render
    mov ecx, 10
    call Sleep
    jmp .loop

.quit:
    call audio_close
    lea rcx, [rel show_cur]
    call write_cstr
    lea rcx, [rel msg_bye]
    call write_cstr
    xor eax, eax
    jmp .done

.fail:
    lea rcx, [rel msg_fail]
    call write_cstr
    mov eax, 1

.done:
    add rsp, 80
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    mov rsp, rbp
    pop rbp
    ret

; ===================== init =====================
init_console:
    sub rsp, 40
    mov ecx, -11
    call GetStdHandle
    mov [rel hout], rax
    mov ecx, 65001
    call SetConsoleOutputCP
    mov rcx, [rel hout]
    lea rdx, [rel conmode]
    call GetConsoleMode
    mov edx, [rel conmode]
    or edx, 5                    ; PROCESSED | VIRTUAL_TERMINAL
    mov rcx, [rel hout]
    call SetConsoleMode
    lea rcx, [rel con_title]
    call SetConsoleTitleA
    add rsp, 40
    ret

init_sine:
    push rbx
    sub rsp, 32
    xor ebx, ebx
.s:
    cmp ebx, 4096
    jge .d
    cvtsi2ss xmm0, ebx
    mulss xmm0, [rel two_pi]
    call sinf
    lea r11, [rel sine]
    movss [r11+rbx*4], xmm0
    inc ebx
    jmp .s
.d:
    add rsp, 32
    pop rbx
    ret

; ===================== audio =====================
audio_open:
    push rbx
    push rsi
    sub rsp, 56
    lea rbx, [rel hdrs]
    lea rsi, [rel pcm]
    xor r10d, r10d
.ib:
    cmp r10d, 4
    jge .op
    mov eax, r10d
    imul eax, eax, 48
    lea r11, [rbx+rax]
    mov eax, r10d
    imul eax, eax, 1024
    lea r9, [rsi+rax]
    mov [r11], r9
    mov dword [r11+8], 1024
    mov dword [r11+12], 0
    mov qword [r11+16], 0
    mov dword [r11+24], 1            ; WHDR_DONE
    mov dword [r11+28], 0
    mov qword [r11+32], 0
    mov qword [r11+40], 0
    inc r10d
    jmp .ib
.op:
    lea rcx, [rel hwo]
    mov edx, -1
    lea r8, [rel wfx]
    xor r9, r9
    mov qword [rsp+32], 0
    mov qword [rsp+40], 0
    call waveOutOpen
    add rsp, 56
    pop rsi
    pop rbx
    ret

audio_close:
    push rbx
    push rsi
    sub rsp, 40
    mov rcx, [rel hwo]
    test rcx, rcx
    jz .d
    call waveOutReset
    ; unprepare all headers before close (avoids WINMM AV)
    xor ebx, ebx
.u:
    cmp ebx, 4
    jge .c
    lea rsi, [rel hdrs]
    mov eax, ebx
    imul eax, eax, 48
    add rsi, rax
    test dword [rsi+24], 2           ; PREPARED?
    jz .un
    mov rcx, [rel hwo]
    mov rdx, rsi
    mov r8d, 48
    call waveOutUnprepareHeader
.un:
    inc ebx
    jmp .u
.c:
    mov rcx, [rel hwo]
    call waveOutClose
    mov qword [rel hwo], 0
.d:
    add rsp, 40
    pop rsi
    pop rbx
    ret

; Safer pump: prepare once, then only refill+Write when DONE.
; Repeated Unprepare/Prepare was crashing in WINMM.dll on Win11.
pump:
    push rbx
    push rsi
    sub rsp, 40
    xor ebx, ebx
.p:
    cmp ebx, 4
    jge .d
    lea rsi, [rel hdrs]
    mov eax, ebx
    imul eax, eax, 48
    add rsi, rax
    test dword [rsi+24], 1           ; DONE?
    jz .n
    ; ensure prepared (first time only)
    test dword [rsi+24], 2           ; PREPARED?
    jnz .filled
    mov dword [rsi+8], 1024          ; dwBufferLength
    mov dword [rsi+12], 0
    mov dword [rsi+28], 0
    mov rcx, [rel hwo]
    mov rdx, rsi
    mov r8d, 48
    call waveOutPrepareHeader
    test eax, eax
    jnz .n
.filled:
    mov rcx, [rsi]
    mov edx, 512
    call fill_buffer
    mov dword [rsi+8], 1024
    mov rcx, [rel hwo]
    mov rdx, rsi
    mov r8d, 48
    call waveOutWrite
.n:
    inc ebx
    jmp .p
.d:
    add rsp, 40
    pop rsi
    pop rbx
    ret

; rcx=int16 dest, edx=frame count
fill_buffer:
    push rbx
    push rsi
    sub rsp, 40
    mov rbx, rcx
    mov esi, edx
.f:
    test esi, esi
    jz .d
    call mix_sample
    mulss xmm0, [rel out_scale]
    cvtss2si eax, xmm0
    cmp eax, 32767
    jle .hi
    mov eax, 32767
.hi:
    cmp eax, -32767
    jge .lo
    mov eax, -32767
.lo:
    mov [rbx], ax
    add rbx, 2
    dec esi
    jmp .f
.d:
    add rsp, 40
    pop rsi
    pop rbx
    ret

; ===================== synth =====================
; voice: +0 active, +4 note, +8 phase.f32, +12 rel_flag,
;        +16 phase_inc.f32, +20 amp.f32, +24 level.f32, +28 pad

; ecx = note
note_on:
    push rbx
    push rsi
    push rdi
    mov ebx, ecx
    xor esi, esi
    mov edi, -1
    mov r8d, -1
    xor r9d, r9d
    movss xmm5, [rel big]
.ns:
    cmp esi, VOICES
    jge .pick
    lea r11, [rel voices]
    mov eax, esi
    shl eax, 5
    add r11, rax
    cmp dword [r11], 0
    jne .act
    cmp edi, 0
    jge .nx
    mov edi, esi
    jmp .nx
.act:
    cmp dword [r11+4], ebx
    jne .q
    cmp r8d, 0
    jge .q
    mov r8d, esi
.q:
    movss xmm0, [r11+24]
    comiss xmm0, xmm5
    jae .nx
    movss xmm5, xmm0
    mov r9d, esi
.nx:
    inc esi
    jmp .ns
.pick:
    cmp r8d, 0
    jl .pf
    mov esi, r8d
    jmp .have
.pf:
    cmp edi, 0
    jl .pq
    mov esi, edi
    jmp .have
.pq:
    mov esi, r9d
.have:
    lea r11, [rel voices]
    mov eax, esi
    shl eax, 5
    add r11, rax
    mov dword [r11], 1
    mov [r11+4], ebx
    mov dword [r11+8], 0
    mov dword [r11+12], 0
    lea rax, [rel freqs]
    movsd xmm0, [rax+rbx*8]
    mulsd xmm0, [rel phase_k]
    cvtsd2ss xmm0, xmm0
    movss [r11+16], xmm0
    movss xmm0, [rel amp0]
    movss [r11+20], xmm0
    movss [r11+24], xmm0
    pop rdi
    pop rsi
    pop rbx
    ret

; ecx=note, edx=pedal(0/1)
note_off:
    push rbx
    mov ebx, ecx
    xor r8d, r8d
.o:
    cmp r8d, VOICES
    jge .od
    lea r11, [rel voices]
    mov eax, r8d
    shl eax, 5
    add r11, rax
    cmp dword [r11], 0
    je .on
    cmp dword [r11+4], ebx
    jne .on
    mov dword [r11+12], 1
    test edx, edx
    jz .fast
    mov eax, 2
    mov [r11+12], eax            ; 2 = pedal release
.fast:
.on:
    inc r8d
    jmp .o
.od:
    pop rbx
    ret

mix_sample:
    push rbx
    push rsi
    sub rsp, 40
    ; Windows x64: xmm6/xmm7 are non-volatile
    movups [rsp], xmm6
    movups [rsp+16], xmm7
    pxor xmm5, xmm5
    xor ebx, ebx
.mv:
    cmp ebx, VOICES
    jge .md
    lea rsi, [rel voices]
    mov eax, ebx
    shl eax, 5
    add rsi, rax
    cmp dword [rsi], 0
    je .mn

    movss xmm0, [rsi+8]
    addss xmm0, [rsi+16]
    movss xmm1, [rel tab_lim]
    comiss xmm0, xmm1
    jb .ph
    subss xmm0, xmm1
.ph:
    movss [rsi+8], xmm0
    cvttss2si eax, xmm0
    and eax, 4095
    lea r11, [rel sine]
    movss xmm0, [r11+rax*4]

    ; 2nd harmonic
    movss xmm2, [rsi+8]
    addss xmm2, xmm2
    comiss xmm2, xmm1
    jb .h2
    subss xmm2, xmm1
.h2:
    cvttss2si eax, xmm2
    and eax, 4095
    movss xmm3, [r11+rax*4]
    mulss xmm3, [rel harm2]
    addss xmm0, xmm3

    ; 3rd
    movss xmm2, [rsi+8]
    mulss xmm2, [rel three]
    comiss xmm2, xmm1
    jb .h3
    subss xmm2, xmm1
.h3:
    cvttss2si eax, xmm2
    and eax, 4095
    movss xmm3, [r11+rax*4]
    mulss xmm3, [rel harm3]
    addss xmm0, xmm3

    ; envelope
    movss xmm4, [rsi+20]
    mov eax, [rsi+12]
    cmp eax, 0
    je .held
    cmp eax, 2
    je .ped
    mulss xmm4, [rel rel_fast]
    jmp .ast
.ped:
    mulss xmm4, [rel rel_ped]
    jmp .ast
.held:
    mulss xmm4, [rel sus_decay]
.ast:
    movss [rsi+20], xmm4
    mulss xmm0, xmm4
    addss xmm5, xmm0

    ; level
    movss xmm7, xmm0
    movd eax, xmm7
    and eax, 0x7fffffff
    movd xmm7, eax
    movss xmm6, [rsi+24]
    mulss xmm6, [rel lv_a]
    mulss xmm7, [rel lv_b]
    addss xmm6, xmm7
    movss [rsi+24], xmm6

    comiss xmm4, [rel silence]
    jae .mn
    mov dword [rsi], 0
.mn:
    inc ebx
    jmp .mv
.md:
    mulss xmm5, [rel master]
    ; soft clip
    movss xmm0, xmm5
    movss xmm1, xmm0
    mulss xmm1, xmm0
    movss xmm2, [rel c27]
    addss xmm2, xmm1
    mulss xmm2, xmm0
    movss xmm3, [rel c9]
    mulss xmm3, xmm1
    addss xmm3, [rel c27]
    divss xmm2, xmm3
    movss xmm0, xmm2

    movss xmm1, xmm0
    movd eax, xmm1
    and eax, 0x7fffffff
    movd xmm1, eax
    movss xmm2, [rel meter]
    comiss xmm1, xmm2
    jbe .nm
    movss [rel meter], xmm1
.nm:
    movups xmm6, [rsp]
    movups xmm7, [rsp+16]
    add rsp, 40
    pop rsi
    pop rbx
    ret

; ===================== input =====================
poll_keys:
    push rbx
    push rsi
    push rdi
    push r12
    sub rsp, 40
    xor ebx, ebx
.k:
    cmp ebx, 32
    jge .space
    lea r11, [rel kc]
    movzx ecx, byte [r11+rbx]
    call GetAsyncKeyState
    mov esi, eax
    lea r11, [rel kn]
    movzx edi, byte [r11+rbx]
    lea r11, [rel held]
    movzx r12d, byte [r11+rdi]
    test si, 0x8000
    jz .up
    test r12d, r12d
    jnz .kn
    mov byte [r11+rdi], 1
    mov ecx, edi
    call note_on
    jmp .kn
.up:
    test r12d, r12d
    jz .kn
    lea r11, [rel held]
    mov byte [r11+rdi], 0
    movzx edx, byte [rel pedal]
    mov ecx, edi
    call note_off
.kn:
    inc ebx
    jmp .k
.space:
    mov ecx, 0x20
    call GetAsyncKeyState
    xor edx, edx
    test ax, 0x8000
    setnz dl
    mov [rel pedal], dl
    mov ecx, 0x1B
    call GetAsyncKeyState
    test ax, 0x8000
    setnz al
    movzx eax, al
    add rsp, 40
    pop r12
    pop rdi
    pop rsi
    pop rbx
    ret

; ===================== UI =====================
write_cstr:
    push rbx
    sub rsp, 48
    mov rbx, rcx
    xor r8d, r8d
.l:
    cmp byte [rbx+r8], 0
    je .w
    inc r8d
    jmp .l
.w:
    mov rcx, [rel hout]
    mov rdx, rbx
    lea r9, [rel written]
    mov qword [rsp+32], 0
    call WriteFile
    add rsp, 48
    pop rbx
    ret

append_str:
    lea r8, [rel screen]
    add r8, 28000
.a:
    cmp rcx, r8
    jae .z
    mov al, [rdx]
    inc rdx
    test al, al
    jz .z
    mov [rcx], al
    inc rcx
    jmp .a
.z:
    mov rax, rcx
    ret

append_byte:
    lea r8, [rel screen]
    add r8, 28000
    cmp rcx, r8
    jae .r
    mov [rcx], dl
    inc rcx
.r:
    mov rax, rcx
    ret

render:
    push rbx
    push rsi
    push rdi
    sub rsp, 48

    lea rbx, [rel screen]
    mov rcx, rbx
    lea rdx, [rel home]
    call append_str
    mov rbx, rax

    mov rcx, rbx
    lea rdx, [rel ui]
    call append_str
    mov rbx, rax

    ; playing list
    mov rcx, rbx
    lea rdx, [rel play_lbl]
    call append_str
    mov rbx, rax
    xor esi, esi
    xor edi, edi
.py:
    cmp esi, 32
    jge .pyd
    lea r11, [rel held]
    cmp byte [r11+rsi], 0
    je .pyn
    mov rcx, rbx
    mov dl, ' '
    call append_byte
    mov rbx, rax
    lea rdx, [rel names4]
    mov eax, esi
    shl eax, 2
    add rdx, rax
    mov rcx, rbx
    call append_str
    mov rbx, rax
    mov edi, 1
.pyn:
    inc esi
    jmp .py
.pyd:
    test edi, edi
    jnz .pnl
    mov rcx, rbx
    lea rdx, [rel play_none]
    call append_str
    mov rbx, rax
.pnl:
    mov rcx, rbx
    mov dl, 10
    call append_byte
    mov rbx, rax

    ; pedal
    cmp byte [rel pedal], 0
    je .poff
    mov rcx, rbx
    lea rdx, [rel ped_on]
    call append_str
    mov rbx, rax
    jmp .p2
.poff:
    mov rcx, rbx
    lea rdx, [rel ped_off]
    call append_str
    mov rbx, rax
.p2:
    mov rcx, rbx
    mov dl, 10
    call append_byte
    mov rbx, rax

    ; meter
    movss xmm0, [rel meter]
    mulss xmm0, [rel meter_decay]
    movss [rel meter], xmm0
    movss xmm0, [rel meter]
    mulss xmm0, [rel meter_scale]
    cvttss2si esi, xmm0
    cmp esi, 0
    jge .mlo
    xor esi, esi
.mlo:
    cmp esi, 24
    jle .mhi
    mov esi, 24
.mhi:
    mov rcx, rbx
    lea rdx, [rel meter_lbl]
    call append_str
    mov rbx, rax
    mov edi, esi
.mb:
    test edi, edi
    jz .me
    mov rcx, rbx
    mov dl, '#'
    call append_byte
    mov rbx, rax
    dec edi
    jmp .mb
.me:
    mov rcx, rbx
    mov dl, 10
    call append_byte
    mov rbx, rax

    mov rcx, rbx
    lea rdx, [rel help]
    call append_str
    mov rbx, rax

    mov rcx, rbx
    lea rdx, [rel clr_eos]
    call append_str
    mov rbx, rax

    lea rcx, [rel screen]
    sub rbx, rcx
    mov [rel screen_len], ebx

    mov rcx, [rel hout]
    lea rdx, [rel screen]
    mov r8d, [rel screen_len]
    lea r9, [rel written]
    mov qword [rsp+32], 0
    call WriteFile

    add rsp, 48
    pop rdi
    pop rsi
    pop rbx
    ret

; ===================== data =====================
section .data
align 8
phase_k:
    dq 0.085333333333        ; 4096/48000
two_pi:
    dd 0.0015339808
tab_lim:
    dd 4096.0
three:
    dd 3.0
harm2:
    dd 0.35
harm3:
    dd 0.15
amp0:
    dd 0.55
sus_decay:
    dd 0.99992
rel_fast:
    dd 0.985
rel_ped:
    dd 0.9994
master:
    dd 0.55
out_scale:
    dd 22000.0
silence:
    dd 0.001
lv_a:
    dd 0.995
lv_b:
    dd 0.005
c27:
    dd 27.0
c9:
    dd 9.0
big:
    dd 1.0e9
meter:
    dd 0
meter_scale:
    dd 40.0
meter_decay:
    dd 0.85
conmode:
    dd 0
written:
    dd 0
screen_len:
    dd 0
pedal:
    db 0

align 8
freqs:
    dq 130.81,138.59,146.83,155.56,164.81,174.61,185.00,196.00
    dq 207.65,220.00,233.08,246.94,261.63,277.18,293.66,311.13
    dq 329.63,349.23,369.99,392.00,415.30,440.00,466.16,493.88
    dq 523.25,554.37,587.33,622.25,659.25,698.46,739.99,783.99

wfx:
    dw 1, 1
    dd 48000
    dd 96000
    dw 2, 16, 0

; VK codes for 32 notes — base white + upar black (classic)
; C3..B3: z 2 x 3 c v 5 b 6 n 7 m
; C4..B4: a w s e d f t g y h u j
; C5..G5: k 9 i 0 o [ = ]
kc:
    db 0x5A,0x32,0x58,0x33,0x43,0x56,0x35,0x42,0x36,0x4E,0x37,0x4D
    db 0x41,0x57,0x53,0x45,0x44,0x46,0x54,0x47,0x59,0x48,0x55,0x4A
    db 0x4B,0x39,0x49,0x30,0x4F,0xDB,0xBB,0xDD
kn:
    db 0,1,2,3,4,5,6,7,8,9,10,11
    db 12,13,14,15,16,17,18,19,20,21,22,23
    db 24,25,26,27,28,29,30,31

home:
    db 27,'[H',0
clr_eos:
    db 27,'[J',0
hide_cur:
    db 27,'[?25l',0
show_cur:
    db 27,'[?25h',0
ui:
    db 13,10
    db '  ==========  ASSEMBLY PIANO (Windows)  ==========',13,10
    db '  Hold keys to play. Space=pedal  ESC=quit',13,10
    db 13,10
    db '      2 3   5 6 7     w e   t y u     9 0  =',13,10
    db '    z x c v b n m   a s d f g h j   k i o [ ]',13,10
    db 13,10,0
play_lbl:
    db '  Playing:',0
play_none:
    db '  (press keys)',0
ped_on:
    db '  PEDAL ON ',0
ped_off:
    db '  Pedal off',0
meter_lbl:
    db '  Level ',0
help:
    db 13,10,'  White (base): z..m  a..j  k i o [ ]',13,10
    db '  Black (upar): 2 3 5 6 7   w e t y u   9 0 =',13,10,0
msg_fail:
    db 'Audio failed. Check Windows sound.',13,10,0
msg_bye:
    db 13,10,'Piano closed.',13,10,0
con_title:
    db 'Assembly Piano',0

; proper 4-byte note names
names4:
    db 'C3',0,0
    db 'C#3',0
    db 'D3',0,0
    db 'D#3',0
    db 'E3',0,0
    db 'F3',0,0
    db 'F#3',0
    db 'G3',0,0
    db 'G#3',0
    db 'A3',0,0
    db 'A#3',0
    db 'B3',0,0
    db 'C4',0,0
    db 'C#4',0
    db 'D4',0,0
    db 'D#4',0
    db 'E4',0,0
    db 'F4',0,0
    db 'F#4',0
    db 'G4',0,0
    db 'G#4',0
    db 'A4',0,0
    db 'A#4',0
    db 'B4',0,0
    db 'C5',0,0
    db 'C#5',0
    db 'D5',0,0
    db 'D#5',0
    db 'E5',0,0
    db 'F5',0,0
    db 'F#5',0
    db 'G5',0,0

section .bss
align 8
hout: resq 1
hwo: resq 1
voices: resb 512
hdrs: resb 192
pcm: resb 4096
sine: resd 4096
screen: resb 32768
held: resb 32
