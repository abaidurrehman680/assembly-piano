// Assembly Piano — macOS Apple Silicon (ARM64)
// Real-time Karplus-Strong strings through AudioQueue.
//
//   clang -o piano piano_macos.s -framework AudioToolbox -framework CoreGraphics
//
// White keys:  z x c v b n m  q w e r t y u  i o p [ ]
// Black keys:   s d  g h j     2 3  5 6 7     9 0  =
// Space = sustain pedal,  ESC = quit.
// Hold a key and the damper stays up. Release it and the note fades.

.equ VOICES, 12
.equ BUFN, 480
.equ VSTRIDE, 32

.macro load_addr reg, sym
    adrp \reg, \sym@PAGE
    add \reg, \reg, \sym@PAGEOFF
.endm

.text
.globl _main
.align 2
_main:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x20, x1
    bl _init_sine
    bl _init_ascii
    cmp w19, #2
    b.lt .Lnotest
    ldr x0, [x20, #8]
    ldrb w1, [x0]
    cmp w1, #'t'
    b.ne .Lnotest
    load_addr x0, _testmode
    mov w1, #1
    strb w1, [x0]
    load_addr x0, _cap_lim
    movz w1, #0x3200
    movk w1, #0x2, lsl #16          // 144000 samples = 3 seconds
    str w1, [x0]
.Lnotest:
    bl _start_audio
    cbnz w0, .Lfail
    load_addr x0, _testmode
    ldrb w0, [x0]
    cbz w0, .Lui
    bl _run_test
    bl _audio_stop
    bl _write_wav
    b .Ldone
.Lui:
    bl _term_on
    mov w0, #2
    load_addr x1, _on_sig
    bl _signal
    mov w0, #15
    load_addr x1, _on_sig
    bl _signal
    bl _run_loop
    bl _audio_stop
    bl _term_off
    mov x0, #1
    load_addr x1, _msg_bye
    bl _write_cstr
.Ldone:
    mov w0, #0
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
.Lfail:
    load_addr x0, _msg_fail
    bl _puts
    mov w0, #1
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

.align 2
_on_sig:
    stp x29, x30, [sp, #-16]!
    bl _term_off
    bl _audio_stop
    mov w0, #0
    bl __exit

// ------------------------------------------------------------
// Startup
// ------------------------------------------------------------
.align 2
_init_sine:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    str d8, [sp, #32]
    load_addr x19, _sine
    load_addr x0, _two_pi_over
    ldr s8, [x0]
    mov w20, #0
.Lsine:
    cmp w20, #4096
    b.ge .Lsine_d
    scvtf s0, w20
    fmul s0, s0, s8
    bl _sinf
    str s0, [x19, w20, uxtw #2]
    add w20, w20, #1
    b .Lsine
.Lsine_d:
    ldr d8, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

.align 2
_init_ascii:
    load_addr x0, _apairs
    load_addr x1, _ascii
.Lai:
    ldrb w2, [x0]
    cbz w2, .Lai_d
    ldrb w3, [x0, #1]
    strb w3, [x1, w2, uxtw]
    add x0, x0, #2
    b .Lai
.Lai_d:
    ret

// ------------------------------------------------------------
// Audio queue
// ------------------------------------------------------------
.align 2
_start_audio:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    load_addr x0, _asbd
    load_addr x1, _sr
    ldr d0, [x1]
    str d0, [x0]
    movz w1, #0x636D
    movk w1, #0x6C70, lsl #16       // 'lpcm'
    str w1, [x0, #8]
    mov w1, #9                      // float | packed
    str w1, [x0, #12]
    mov w1, #4
    str w1, [x0, #16]
    mov w1, #1
    str w1, [x0, #20]
    mov w1, #4
    str w1, [x0, #24]
    mov w1, #1
    str w1, [x0, #28]
    mov w1, #32
    str w1, [x0, #32]
    str wzr, [x0, #36]
    load_addr x0, _asbd
    load_addr x1, _aq_callback
    mov x2, #0
    mov x3, #0
    mov x4, #0
    mov w5, #0
    load_addr x6, _queue
    bl _AudioQueueNewOutput
    cbnz w0, .Lsa_fail
    mov w19, #0
.Lsa_alloc:
    cmp w19, #3
    b.ge .Lsa_go
    load_addr x0, _queue
    ldr x0, [x0]
    mov w1, #2048
    load_addr x2, _tmpbuf
    bl _AudioQueueAllocateBuffer
    cbnz w0, .Lsa_fail
    load_addr x2, _tmpbuf
    ldr x0, [x2]
    load_addr x1, _abuf
    str x0, [x1, w19, uxtw #3]
    mov x0, #0
    load_addr x1, _queue
    ldr x1, [x1]
    load_addr x2, _abuf
    ldr x2, [x2, w19, uxtw #3]
    bl _aq_callback
    add w19, w19, #1
    b .Lsa_alloc
.Lsa_go:
    load_addr x0, _queue
    ldr x0, [x0]
    mov w1, #1
    fmov s0, #1.0
    bl _AudioQueueSetParameter
    load_addr x0, _queue
    ldr x0, [x0]
    mov x1, #0
    bl _AudioQueueStart
    cbnz w0, .Lsa_fail
    mov w0, #0
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
.Lsa_fail:
    mov w0, #1
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

.align 2
_audio_stop:
    stp x29, x30, [sp, #-16]!
    load_addr x0, _queue
    ldr x0, [x0]
    cbz x0, .Las_d
    mov w1, #1
    bl _AudioQueueStop
.Las_d:
    ldp x29, x30, [sp], #16
    ret

.align 2
_aq_callback:
    stp x29, x30, [sp, #-64]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    mov x19, x1
    mov x20, x2
    load_addr x0, _cb_count
    ldr w1, [x0]
    add w1, w1, #1
    str w1, [x0]
    bl _process_commands
    ldr w21, [x20]
    lsr w21, w21, #2
    ldr x22, [x20, #8]
    mov w23, #0
.Lcb_loop:
    cmp w23, w21
    b.ge .Lcb_done
    bl _mix_sample
    str s0, [x22], #4
    add w23, w23, #1
    b .Lcb_loop
.Lcb_done:
    ldr w0, [x20]
    str w0, [x20, #16]
    mov x0, x19
    mov x1, x20
    mov w2, #0
    mov x3, #0
    bl _AudioQueueEnqueueBuffer
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

// ------------------------------------------------------------
// Commands and voices
// ------------------------------------------------------------
.align 2
_push_cmd:                          // w0 = op (1 on, 2 off, 3 pedal-off), w1 = note
    mov w2, w0
    mov w3, w1
    load_addr x4, _cmd_w
    ldr w5, [x4]
    load_addr x6, _cmd_r
    ldar w7, [x6]
    sub w8, w5, w7
    cmp w8, #112
    b.hs .Lpush_drop
    and w8, w5, #127
    load_addr x6, _cmds
    add x6, x6, w8, uxtw #3
    str w2, [x6]
    str w3, [x6, #4]
    add w5, w5, #1
    stlr w5, [x4]
.Lpush_drop:
    ret

.align 2
_process_commands:
    stp x29, x30, [sp, #-64]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
.Lpc:
    load_addr x19, _cmd_r
    ldr w20, [x19]
    load_addr x21, _cmd_w
    ldar w22, [x21]
    cmp w20, w22
    b.eq .Lpcdone
    and w23, w20, #127
    load_addr x1, _cmds
    add x1, x1, w23, uxtw #3
    ldr w24, [x1]
    ldr w23, [x1, #4]
    cmp w24, #1
    b.ne .Lpcoff
    mov w0, w23
    bl _note_on
    b .Lpcinc
.Lpcoff:
    cmp w24, #2
    b.eq .Lpcfast
    cmp w24, #3
    b.ne .Lpcinc
    mov w0, w23
    mov w1, #1
    bl _note_off
    b .Lpcinc
.Lpcfast:
    mov w0, w23
    mov w1, #0
    bl _note_off
.Lpcinc:
    add w20, w20, #1
    stlr w20, [x19]
    b .Lpc
.Lpcdone:
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

// w0 = note 0..31. Audio thread only.
.align 2
_note_on:
    stp x29, x30, [sp, #-128]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp x25, x26, [sp, #64]
    stp x27, x28, [sp, #80]
    stp d8, d9, [sp, #96]
    mov w19, w0
    mov w27, #0
    mov w21, #-1
    mov w22, #-1
    mov w23, #0
    load_addr x0, _big
    ldr s9, [x0]
.Lno_s:
    cmp w27, #VOICES
    b.ge .Lno_pick
    load_addr x0, _voices
    mov w2, w27
    add x1, x0, x2, lsl #5
    ldr w2, [x1]
    cbnz w2, .Lno_act
    cmp w22, #0
    b.ge .Lno_next
    mov w22, w27
    b .Lno_next
.Lno_act:
    ldr w2, [x1, #4]
    cmp w2, w19
    b.ne .Lno_q
    cmp w21, #0
    b.ge .Lno_q
    mov w21, w27
.Lno_q:
    ldr s0, [x1, #24]
    fcmp s0, s9
    b.ge .Lno_next
    fmov s9, s0
    mov w23, w27
.Lno_next:
    add w27, w27, #1
    b .Lno_s
.Lno_pick:
    cmp w21, #0
    b.lt .Lno_pf
    mov w20, w21
    b .Lno_have
.Lno_pf:
    cmp w22, #0
    b.lt .Lno_pq
    mov w20, w22
    b .Lno_have
.Lno_pq:
    mov w20, w23
.Lno_have:
    load_addr x0, _voices
    mov w1, w20
    add x25, x0, x1, lsl #5
    load_addr x0, _vbuf
    mov w1, #BUFN
    mul w1, w20, w1
    add x26, x0, w1, uxtw #2
    load_addr x0, _freqs
    ldr d0, [x0, w19, uxtw #3]
    load_addr x0, _sr
    ldr d1, [x0]
    fdiv d0, d1, d0
    fcvtns w24, d0
    cmp w24, #16
    b.ge .Lno_n1
    mov w24, #16
.Lno_n1:
    cmp w24, #470
    b.le .Lno_n2
    mov w24, #470
.Lno_n2:
    load_addr x28, _rng
    mov w27, #0
.Lno_fill:
    cmp w27, w24
    b.ge .Lno_fill_d
    ldr w0, [x28]
    movz w1, #0x660D
    movk w1, #0x19, lsl #16         // 1664525
    mul w0, w0, w1
    movz w1, #0xF35F
    movk w1, #0x3C6E, lsl #16       // 1013904223
    add w0, w0, w1
    str w0, [x28]
    lsr w1, w0, #16
    and w1, w1, #0xFFFF
    sub w1, w1, #32768
    scvtf s0, w1
    load_addr x0, _inv32768
    ldr s1, [x0]
    fmul s0, s0, s1
    fmov s1, #0.5
    fmul s0, s0, s1
    str s0, [x26, w27, uxtw #2]
    add w27, w27, #1
    b .Lno_fill
.Lno_fill_d:
    mov w27, #0
.Lno_pass:
    cmp w27, #2
    b.ge .Lno_pass_d
    mov w0, #0
.Lno_sm:
    sub w1, w24, #1
    cmp w0, w1
    b.ge .Lno_pass_n
    ldr s0, [x26, w0, uxtw #2]
    add w2, w0, #1
    ldr s1, [x26, w2, uxtw #2]
    fadd s0, s0, s1
    fmov s1, #0.5
    fmul s0, s0, s1
    str s0, [x26, w0, uxtw #2]
    add w0, w0, #1
    b .Lno_sm
.Lno_pass_n:
    add w27, w27, #1
    b .Lno_pass
.Lno_pass_d:
    mov w27, #0
.Lno_blend:
    cmp w27, w24
    b.ge .Lno_blend_d
    // fundamental
    mov w0, #4096
    mul w0, w27, w0
    udiv w0, w0, w24
    and w0, w0, #4095
    load_addr x1, _sine
    ldr s0, [x1, w0, uxtw #2]
    // 2nd harmonic
    mov w0, #8192
    mul w0, w27, w0
    udiv w0, w0, w24
    and w0, w0, #4095
    ldr s1, [x1, w0, uxtw #2]
    // 3rd harmonic
    mov w0, #12288
    mul w0, w27, w0
    udiv w0, w0, w24
    and w0, w0, #4095
    ldr s4, [x1, w0, uxtw #2]
    ldr s2, [x26, w27, uxtw #2]
    load_addr x2, _k_sine
    ldr s3, [x2]
    fmul s0, s0, s3
    load_addr x2, _k_sine2
    ldr s3, [x2]
    fmul s1, s1, s3
    load_addr x2, _k_sine3
    ldr s3, [x2]
    fmul s4, s4, s3
    load_addr x2, _k_noise
    ldr s3, [x2]
    fmul s2, s2, s3
    fadd s0, s0, s1
    fadd s0, s0, s4
    fadd s0, s0, s2
    // soft hammer window: |sin(pi * t)| from the sine table
    mov w0, #2048
    mul w0, w27, w0
    udiv w0, w0, w24
    and w0, w0, #4095
    ldr s1, [x1, w0, uxtw #2]
    fabs s1, s1
    fmul s0, s0, s1
    str s0, [x26, w27, uxtw #2]
    add w27, w27, #1
    b .Lno_blend
.Lno_blend_d:
    str w24, [x25, #8]
    str wzr, [x25, #12]
    str wzr, [x25, #16]
    load_addr x1, _decay0
    ldr s0, [x1]
    scvtf s1, w19
    load_addr x1, _decay_k
    ldr s2, [x1]
    fmul s1, s1, s2
    fsub s0, s0, s1
    str s0, [x25, #20]
    fmov s0, #0.5
    str s0, [x25, #24]
    load_addr x1, _hammer0
    ldr s0, [x1]
    str s0, [x25, #28]
    str w19, [x25, #4]
    mov w0, #1
    str w0, [x25]
    ldp d8, d9, [sp, #96]
    ldp x27, x28, [sp, #80]
    ldp x25, x26, [sp, #64]
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #128
    ret

// w0 = note, w1 = 1 if pedal (slow release)
.align 2
_note_off:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov w19, w0
    mov w20, w1
    mov w21, #0
.Lnof:
    cmp w21, #VOICES
    b.ge .Lnof_d
    load_addr x0, _voices
    mov w1, w21
    add x22, x0, x1, lsl #5
    ldr w0, [x22]
    cbz w0, .Lnof_n
    ldr w0, [x22, #4]
    cmp w0, w19
    b.ne .Lnof_n
    cmp w20, #0
    b.eq .Lnof_fast
    load_addr x1, _rel_pedal
    b .Lnof_st
.Lnof_fast:
    load_addr x1, _rel_fast
.Lnof_st:
    ldr s0, [x1]
    str s0, [x22, #20]
    str wzr, [x22, #28]            // cut hammer
.Lnof_n:
    add w21, w21, #1
    b .Lnof
.Lnof_d:
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

// returns sample in s0
.align 2
_mix_sample:
    stp x29, x30, [sp, #-96]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp d8, d9, [sp, #64]
    stp d10, d11, [sp, #80]
    fmov s8, #0.0
    mov w19, #0
.Lmx:
    cmp w19, #VOICES
    b.ge .Lmx_d
    load_addr x0, _voices
    mov w1, w19
    add x20, x0, x1, lsl #5
    ldr w0, [x20]
    cbz w0, .Lmx_n
    ldr w21, [x20, #12]
    ldr w22, [x20, #8]
    cbz w22, .Lmx_n
    load_addr x23, _vbuf
    mov w0, #BUFN
    mul w0, w19, w0
    add x23, x23, w0, uxtw #2
    ldr s0, [x23, w21, uxtw #2]
    ldr s1, [x20, #16]
    fadd s2, s0, s1
    fmov s3, #0.5
    fmul s2, s2, s3
    ldr s3, [x20, #20]
    fmul s2, s2, s3
    str s2, [x23, w21, uxtw #2]
    str s0, [x20, #16]
    add w21, w21, #1
    cmp w21, w22
    b.lt .Lmx_pos
    mov w21, #0
.Lmx_pos:
    str w21, [x20, #12]
    fadd s8, s8, s0
    fabs s3, s0
    ldr s4, [x20, #24]
    load_addr x1, _lv_a
    ldr s5, [x1]
    fmul s4, s4, s5
    load_addr x1, _lv_b
    ldr s5, [x1]
    fmul s5, s3, s5
    fadd s4, s4, s5
    str s4, [x20, #24]
    ldr s1, [x20, #28]
    load_addr x1, _ham_tiny
    ldr s5, [x1]
    fcmp s1, s5
    b.lt .Lmx_noham
    load_addr x1, _rng
    ldr w0, [x1]
    movz w2, #0x660D
    movk w2, #0x19, lsl #16
    mul w0, w0, w2
    movz w2, #0xF35F
    movk w2, #0x3C6E, lsl #16
    add w0, w0, w2
    str w0, [x1]
    lsr w2, w0, #16
    and w2, w2, #0xFFFF
    sub w2, w2, #32768
    scvtf s6, w2
    load_addr x1, _inv32768
    ldr s7, [x1]
    fmul s6, s6, s7
    load_addr x1, _hammer_amp
    ldr s7, [x1]
    fmul s6, s6, s7
    fmul s6, s6, s1
    fadd s8, s8, s6
    load_addr x1, _hammer_decay
    ldr s7, [x1]
    fmul s1, s1, s7
    str s1, [x20, #28]
.Lmx_noham:
    ldr s4, [x20, #24]
    load_addr x1, _silence
    ldr s5, [x1]
    fcmp s4, s5
    b.ge .Lmx_n
    ldr s1, [x20, #28]
    load_addr x1, _ham_eps
    ldr s5, [x1]
    fcmp s1, s5
    b.ge .Lmx_n
    str wzr, [x20]
.Lmx_n:
    add w19, w19, #1
    b .Lmx
.Lmx_d:
    load_addr x1, _hpx
    ldr s1, [x1]
    load_addr x2, _hpy
    ldr s2, [x2]
    fsub s3, s8, s1
    load_addr x3, _hpR
    ldr s4, [x3]
    fmul s2, s2, s4
    fadd s3, s3, s2
    str s8, [x1]
    str s3, [x2]
    load_addr x1, _lp
    ldr s1, [x1]
    fsub s2, s3, s1
    load_addr x2, _lpA
    ldr s4, [x2]
    fmul s2, s2, s4
    fadd s1, s1, s2
    str s1, [x1]
    load_addr x1, _master
    ldr s2, [x1]
    fmul s0, s1, s2
    fmul s1, s0, s0
    load_addr x1, _c27
    ldr s2, [x1]
    fadd s3, s2, s1
    fmul s3, s3, s0
    load_addr x1, _c9
    ldr s4, [x1]
    fmul s4, s4, s1
    fadd s4, s4, s2
    fdiv s0, s3, s4
    fabs s1, s0
    load_addr x1, _meter
    ldr s2, [x1]
    fcmp s1, s2
    b.le .Lmx_nom
    str s1, [x1]
.Lmx_nom:
    load_addr x1, _cap_pos
    ldr w2, [x1]
    load_addr x3, _cap_lim
    ldr w4, [x3]
    cmp w2, w4
    b.ge .Lmx_nocap
    load_addr x3, _capture
    str s0, [x3, w2, uxtw #2]
    add w2, w2, #1
    str w2, [x1]
.Lmx_nocap:
    ldp d10, d11, [sp, #80]
    ldp d8, d9, [sp, #64]
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #96
    ret

// ------------------------------------------------------------
// Terminal, input, UI
// ------------------------------------------------------------
.align 2
_term_on:
    stp x29, x30, [sp, #-16]!
    mov w0, #0
    load_addr x1, _told
    bl _tcgetattr
    cbnz w0, .Lton_skip
    load_addr x0, _told
    load_addr x1, _tnew
    mov w2, #72
.Lton_cp:
    ldrb w3, [x0], #1
    strb w3, [x1], #1
    subs w2, w2, #1
    b.ne .Lton_cp
    load_addr x1, _tnew
    ldr x0, [x1, #24]
    mov w2, #0x508                  // ICANON | ECHO | IEXTEN
    bic x0, x0, x2
    str x0, [x1, #24]
    strb wzr, [x1, #48]
    strb wzr, [x1, #49]
    mov x0, #0
    mov w1, #0
    load_addr x2, _tnew
    bl _tcsetattr
    load_addr x0, _term_active
    mov w1, #1
    strb w1, [x0]
    mov x0, #1
    load_addr x1, _enter_alt
    bl _write_cstr
    mov x0, #1
    load_addr x1, _hide_cur
    bl _write_cstr
.Lton_skip:
    ldp x29, x30, [sp], #16
    ret

.align 2
_term_off:
    stp x29, x30, [sp, #-16]!
    load_addr x0, _term_active
    ldrb w1, [x0]
    cbz w1, .Ltoff_d
    strb wzr, [x0]
    mov x0, #1
    load_addr x1, _show_cur
    bl _write_cstr
    mov x0, #1
    load_addr x1, _leave_alt
    bl _write_cstr
    mov x0, #0
    mov w1, #0
    load_addr x2, _told
    bl _tcsetattr
.Ltoff_d:
    ldp x29, x30, [sp], #16
    ret

.align 2
_run_loop:
    stp x29, x30, [sp, #-16]!
    bl _draw
.Lrl:
    mov w0, #33
    bl _sleep_ms
    bl _input_frame
    cbnz w0, .Lrl_d
    bl _draw
    b .Lrl
.Lrl_d:
    ldp x29, x30, [sp], #16
    ret

// returns w0 = 1 if quit
.align 2
_input_frame:
    stp x29, x30, [sp, #-64]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    load_addr x0, _cg_works
    ldrb w0, [x0]
    cbnz w0, .Lin_cgflash
    mov w19, #0
.Lin_flash:
    cmp w19, #32
    b.ge .Lin_cgflash
    load_addr x1, _flash
    ldrb w2, [x1, w19, uxtw]
    cbz w2, .Lin_fn
    sub w2, w2, #1
    strb w2, [x1, w19, uxtw]
    cbnz w2, .Lin_fn
    load_addr x1, _held
    strb wzr, [x1, w19, uxtw]
.Lin_fn:
    add w19, w19, #1
    b .Lin_flash
.Lin_cgflash:
    mov w19, #0
.Lin_k:
    cmp w19, #32
    b.ge .Lin_space
    load_addr x1, _kc
    ldrb w1, [x1, w19, uxtw]
    mov w0, #1
    bl _CGEventSourceKeyState
    mov w21, w0
    load_addr x1, _kn
    ldrb w20, [x1, w19, uxtw]
    load_addr x1, _held
    ldrb w22, [x1, w20, uxtw]
    cbz w21, .Lin_up
    load_addr x1, _cg_works
    mov w2, #1
    strb w2, [x1]
    cbnz w22, .Lin_kn
    load_addr x1, _held
    mov w2, #1
    strb w2, [x1, w20, uxtw]
    mov w0, #1
    mov w1, w20
    bl _push_cmd
    b .Lin_kn
.Lin_up:
    load_addr x1, _cg_works
    ldrb w2, [x1]
    cbz w2, .Lin_kn
    cbz w22, .Lin_kn
    load_addr x1, _held
    strb wzr, [x1, w20, uxtw]
    load_addr x1, _pedal
    ldrb w2, [x1]
    cmp w2, #0
    mov w0, #2
    cinc w0, w0, ne                 // pedal -> op 3
    mov w1, w20
    bl _push_cmd
.Lin_kn:
    add w19, w19, #1
    b .Lin_k
.Lin_space:
    mov w0, #1
    mov w1, #49                     // space
    bl _CGEventSourceKeyState
    load_addr x1, _cg_works
    ldrb w2, [x1]
    cbz w2, .Lin_esc
    load_addr x1, _pedal
    cmp w0, #0
    cset w0, ne
    strb w0, [x1]
.Lin_esc:
    mov w0, #1
    mov w1, #53                     // escape
    bl _CGEventSourceKeyState
    cbnz w0, .Lin_quit
    mov x0, #0
    load_addr x1, _rdbuf
    mov w2, #32
    bl _read
    cmp w0, #0
    b.le .Lin_live
    mov w19, w0
    mov w20, #0
.Lin_rd:
    cmp w20, w19
    b.ge .Lin_live
    load_addr x1, _rdbuf
    ldrb w21, [x1, w20, uxtw]
    cmp w21, #27
    b.eq .Lin_quit
    cmp w21, #' '
    b.ne .Lin_note
    load_addr x1, _cg_works
    ldrb w2, [x1]
    cbnz w2, .Lin_rdn
    load_addr x1, _pedal
    mov w2, #1
    strb w2, [x1]
    load_addr x1, _pedal_t
    mov w2, #20
    strb w2, [x1]
    b .Lin_rdn
.Lin_note:
    load_addr x1, _cg_works
    ldrb w2, [x1]
    cbnz w2, .Lin_rdn
    load_addr x1, _ascii
    ldrb w2, [x1, w21, uxtw]
    cbz w2, .Lin_rdn
    sub w2, w2, #1
    mov w0, #1
    mov w1, w2
    bl _push_cmd
    load_addr x1, _held
    mov w3, #1
    strb w3, [x1, w2, uxtw]
    load_addr x1, _flash
    mov w3, #12
    strb w3, [x1, w2, uxtw]
.Lin_rdn:
    add w20, w20, #1
    b .Lin_rd
.Lin_live:
    load_addr x1, _cg_works
    ldrb w1, [x1]
    cbnz w1, .Lin_ok
    load_addr x1, _pedal_t
    ldrb w2, [x1]
    cbz w2, .Lin_ped0
    sub w2, w2, #1
    strb w2, [x1]
    cbnz w2, .Lin_ok
.Lin_ped0:
    load_addr x1, _cg_works
    ldrb w1, [x1]
    cbnz w1, .Lin_ok
    load_addr x1, _pedal
    strb wzr, [x1]
.Lin_ok:
    mov w0, #0
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret
.Lin_quit:
    mov w0, #1
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

.align 2
_draw:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    bl _render
    mov x0, #1
    load_addr x1, _screen
    load_addr x2, _screen_len
    ldr w2, [x2]
    bl _write
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

.align 2
_render:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    load_addr x19, _screen
    mov x20, x19
    mov x0, x20
    load_addr x1, _home
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _title_c
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _title
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _reset
    bl _append_str
    mov x20, x0
    mov x0, x20
    mov w1, #10
    bl _append_byte
    mov x20, x0
    mov x0, x20
    load_addr x1, _dim_c
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _subtitle
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _reset
    bl _append_str
    mov x20, x0
    mov x0, x20
    mov w1, #10
    bl _append_byte
    mov x20, x0
    mov x0, x20
    load_addr x1, _dim_c
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _rule
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _reset
    bl _append_str
    mov x20, x0
    mov x0, x20
    mov w1, #10
    bl _append_byte
    mov x20, x0
    mov x0, x20
    mov w1, #10
    bl _append_byte
    mov x20, x0
    mov x0, x20
    mov w1, #0
    bl _draw_black_row
    mov x20, x0
    mov x0, x20
    mov w1, #1
    bl _draw_black_row
    mov x20, x0
    mov x0, x20
    mov w1, #0
    bl _draw_white_row
    mov x20, x0
    mov x0, x20
    mov w1, #1
    bl _draw_white_row
    mov x20, x0
    mov x0, x20
    mov w1, #2
    bl _draw_white_row
    mov x20, x0
    mov x0, x20
    mov w1, #3
    bl _draw_white_row
    mov x20, x0
    mov x0, x20
    mov w1, #10
    bl _append_byte
    mov x20, x0
    // playing
    mov x0, x20
    load_addr x1, _gold_c
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _play_lbl
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _reset
    bl _append_str
    mov x20, x0
    mov w21, #0
    mov w22, #0
.Lplay:
    cmp w21, #32
    b.ge .Lplay_d
    load_addr x1, _held
    ldrb w2, [x1, w21, uxtw]
    cbz w2, .Lplay_n
    mov x0, x20
    mov w1, #' '
    bl _append_byte
    mov x20, x0
    load_addr x1, _names
    add x1, x1, w21, uxtw #2
    mov x0, x20
    bl _append_str
    mov x20, x0
    mov w22, #1
.Lplay_n:
    add w21, w21, #1
    b .Lplay
.Lplay_d:
    cbnz w22, .Lplay_nl
    mov x0, x20
    load_addr x1, _play_none
    bl _append_str
    mov x20, x0
.Lplay_nl:
    mov x0, x20
    mov w1, #10
    bl _append_byte
    mov x20, x0
    // meter
    mov x0, x20
    load_addr x1, _dim_c
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _meter_lbl
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _reset
    bl _append_str
    mov x20, x0
    load_addr x1, _meter
    ldr s0, [x1]
    load_addr x2, _meter_decay
    ldr s1, [x2]
    fmul s2, s0, s1
    str s2, [x1]
    load_addr x2, _meter_scale
    ldr s1, [x2]
    fmul s0, s0, s1
    fcvtzs w21, s0
    cmp w21, #0
    b.ge .Lm_lo
    mov w21, #0
.Lm_lo:
    cmp w21, #22
    b.le .Lm_hi
    mov w21, #22
.Lm_hi:
    mov x0, x20
    load_addr x1, _green_c
    bl _append_str
    mov x20, x0
    mov x0, x20
    mov w1, w21
    bl _append_blocks
    mov x20, x0
    mov x0, x20
    load_addr x1, _dim_c
    bl _append_str
    mov x20, x0
    mov w1, #22
    sub w1, w1, w21
    mov x0, x20
    bl _append_blocks
    mov x20, x0
    mov x0, x20
    load_addr x1, _reset
    bl _append_str
    mov x20, x0
    mov x0, x20
    mov w1, #10
    bl _append_byte
    mov x20, x0
    // pedal
    mov x0, x20
    load_addr x1, _pedal
    ldrb w21, [x1]
    cbz w21, .Lped_off
    mov x0, x20
    load_addr x1, _green_c
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _ped_on
    bl _append_str
    mov x20, x0
    b .Lped_nl
.Lped_off:
    mov x0, x20
    load_addr x1, _dim_c
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _ped_off_s
    bl _append_str
    mov x20, x0
.Lped_nl:
    mov x0, x20
    load_addr x1, _reset
    bl _append_str
    mov x20, x0
    mov x0, x20
    mov w1, #10
    bl _append_byte
    mov x20, x0
    mov x0, x20
    mov w1, #10
    bl _append_byte
    mov x20, x0
    mov x0, x20
    load_addr x1, _dim_c
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _help
    bl _append_str
    mov x20, x0
    mov x0, x20
    load_addr x1, _reset
    bl _append_str
    mov x20, x0
    mov x0, x20
    mov w1, #10
    bl _append_byte
    mov x20, x0
    mov x0, x20
    load_addr x1, _clr_eos
    bl _append_str
    mov x20, x0
    sub x0, x20, x19
    load_addr x1, _screen_len
    str w0, [x1]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

// x0 = cursor, w1 = 0 caps, 1 letters. returns x0
.align 2
_draw_black_row:
    stp x29, x30, [sp, #-64]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    mov x19, x0
    mov w24, w1
    mov x0, x19
    mov w1, #2
    bl _append_spaces
    mov x19, x0
    mov w22, #0
    mov w23, #0
.Ldbr:
    cmp w22, #76
    b.ge .Ldbr_nl
    cmp w23, #13
    b.ge .Ldbr_sp
    load_addr x1, _bcol
    ldrb w2, [x1, w23, uxtw]
    cmp w22, w2
    b.ne .Ldbr_sp
    load_addr x1, _bnote
    ldrb w20, [x1, w23, uxtw]
    load_addr x1, _held
    ldrb w2, [x1, w20, uxtw]
    mov x0, x19
    cbz w2, .Ldbr_n
    mov w1, #208
    mov w2, #16
    b .Ldbr_c
.Ldbr_n:
    mov w1, #238
    mov w2, #252
.Ldbr_c:
    bl _set_color
    mov x19, x0
    cmp w24, #0
    b.ne .Ldbr_let
    mov x0, x19
    load_addr x1, _lblock
    bl _append_str
    mov x19, x0
    mov x0, x19
    load_addr x1, _lblock
    bl _append_str
    mov x19, x0
    b .Ldbr_rs
.Ldbr_let:
    load_addr x1, _blet
    ldrb w1, [x1, w23, uxtw]
    mov x0, x19
    bl _append_byte
    mov x19, x0
    mov x0, x19
    mov w1, #' '
    bl _append_byte
    mov x19, x0
.Ldbr_rs:
    mov x0, x19
    load_addr x1, _reset
    bl _append_str
    mov x19, x0
    add w22, w22, #2
    add w23, w23, #1
    b .Ldbr
.Ldbr_sp:
    mov x0, x19
    mov w1, #' '
    bl _append_byte
    mov x19, x0
    add w22, w22, #1
    b .Ldbr
.Ldbr_nl:
    mov x0, x19
    mov w1, #10
    bl _append_byte
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

// x0 cursor, w1 mode 0 top, 1 letter, 2 name, 3 bottom
.align 2
_draw_white_row:
    stp x29, x30, [sp, #-64]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    mov x19, x0
    mov w24, w1
    mov x0, x19
    mov w1, #2
    bl _append_spaces
    mov x19, x0
    mov w23, #0
.Ldwr:
    cmp w23, #19
    b.ge .Ldwr_nl
    load_addr x1, _wnote
    ldrb w20, [x1, w23, uxtw]
    load_addr x1, _held
    ldrb w2, [x1, w20, uxtw]
    mov x0, x19
    cbz w2, .Ldwr_n
    mov w1, #220
    mov w2, #16
    b .Ldwr_c
.Ldwr_n:
    mov w1, #231
    mov w2, #236
.Ldwr_c:
    bl _set_color
    mov x19, x0
    cmp w24, #1
    b.eq .Ldwr_let
    cmp w24, #2
    b.eq .Ldwr_nm
    mov x0, x19
    mov w1, #4
    bl _append_blocks
    mov x19, x0
    b .Ldwr_rs
.Ldwr_let:
    mov x0, x19
    mov w1, #' '
    bl _append_byte
    mov x19, x0
    mov x0, x19
    mov w1, #' '
    bl _append_byte
    mov x19, x0
    load_addr x1, _wlet
    ldrb w1, [x1, w23, uxtw]
    mov x0, x19
    bl _append_byte
    mov x19, x0
    mov x0, x19
    mov w1, #' '
    bl _append_byte
    mov x19, x0
    b .Ldwr_rs
.Ldwr_nm:
    mov x0, x19
    mov w1, #' '
    bl _append_byte
    mov x19, x0
    load_addr x1, _names
    add x1, x1, w20, uxtw #2
    ldrb w1, [x1]
    mov x0, x19
    bl _append_byte
    mov x19, x0
    load_addr x1, _names
    add x1, x1, w20, uxtw #2
    ldrb w1, [x1, #1]
    mov x0, x19
    bl _append_byte
    mov x19, x0
    mov x0, x19
    mov w1, #' '
    bl _append_byte
    mov x19, x0
.Ldwr_rs:
    mov x0, x19
    load_addr x1, _reset
    bl _append_str
    mov x19, x0
    add w23, w23, #1
    b .Ldwr
.Ldwr_nl:
    mov x0, x19
    mov w1, #10
    bl _append_byte
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

// x0 dest, w1 bg, w2 fg -> x0
// macOS arm64 puts variadic snprintf args on the stack, not in x3/x4.
.align 2
_set_color:
    stp x29, x30, [sp, #-80]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov w20, w1
    mov w21, w2
    sub sp, sp, #64
    uxtw x8, w20
    uxtw x9, w21
    str x8, [sp]
    str x9, [sp, #8]
    add x0, sp, #16
    mov x1, #40
    load_addr x2, _fmt_color
    bl _snprintf
    mov x0, x19
    add x1, sp, #16
    bl _append_str
    mov x2, x0
    add sp, sp, #64
    mov x0, x2
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #80
    ret

// x0 dest, w1 count of blocks -> x0
.align 2
_append_blocks:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w20, w1
.Lab:
    cbz w20, .Lab_d
    mov x0, x19
    load_addr x1, _block
    bl _append_str
    mov x19, x0
    sub w20, w20, #1
    b .Lab
.Lab_d:
    mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

.align 2
_append_spaces:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w20, w1
.Lasp:
    cbz w20, .Lasp_d
    mov x0, x19
    mov w1, #' '
    bl _append_byte
    mov x19, x0
    sub w20, w20, #1
    b .Lasp
.Lasp_d:
    mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

.align 2
_append_str:                        // x0 dest, x1 src -> x0 at terminating NUL
    load_addr x3, _screen
    mov w4, #30000
    add x3, x3, w4, uxtw
.Las1:
    cmp x0, x3
    b.hs .Las2
    ldrb w2, [x1], #1
    cbz w2, .Las2
    strb w2, [x0], #1
    b .Las1
.Las2:
    cmp x0, x3
    b.hs .Las3
    strb wzr, [x0]
.Las3:
    ret

.align 2
_append_byte:                       // x0 dest, w1 byte -> x0
    load_addr x3, _screen
    mov w4, #30000
    add x3, x3, w4, uxtw
    cmp x0, x3
    b.hs .Labx
    strb w1, [x0], #1
    strb wzr, [x0]
.Labx:
    ret

.align 2
_write_cstr:                        // x0 fd, x1 cstr
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    mov x2, x1
.Lwc:
    ldrb w3, [x2], #1
    cbnz w3, .Lwc
    sub x2, x2, x20
    sub x2, x2, #1
    mov x0, x19
    mov x1, x20
    bl _write
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

.align 2
_sleep_ms:                          // w0 milliseconds (under 2000)
    stp x29, x30, [sp, #-16]!
    movz w1, #0x4240
    movk w1, #0xF, lsl #16          // 1000000
    mul w0, w0, w1
    load_addr x1, _ts
    str xzr, [x1]
    uxtw x0, w0
    str x0, [x1, #8]
    mov x0, x1
    mov x1, #0
    bl _nanosleep
    ldp x29, x30, [sp], #16
    ret

// ------------------------------------------------------------
// Self-test: play a chord, write a wav, print the peak
// ------------------------------------------------------------
.align 2
_run_test:
    stp x29, x30, [sp, #-32]!
    str x19, [sp, #16]
    mov w0, #1
    mov w1, #12                     // C4
    bl _push_cmd
    mov w0, #220
    bl _sleep_ms
    mov w0, #1
    mov w1, #16                     // E4
    bl _push_cmd
    mov w0, #220
    bl _sleep_ms
    mov w0, #1
    mov w1, #19                     // G4
    bl _push_cmd
    mov w0, #220
    bl _sleep_ms
    mov w0, #1
    mov w1, #24                     // C5
    bl _push_cmd
    mov w0, #700
    bl _sleep_ms
    mov w0, #2
    mov w1, #12
    bl _push_cmd
    mov w0, #2
    mov w1, #16
    bl _push_cmd
    mov w0, #2
    mov w1, #19
    bl _push_cmd
    mov w0, #2
    mov w1, #24
    bl _push_cmd
    mov w0, #500
    bl _sleep_ms
    // light a few keys and dump one frame
    load_addr x0, _held
    mov w1, #1
    strb w1, [x0, #12]
    strb w1, [x0, #16]
    strb w1, [x0, #19]
    strb w1, [x0, #24]
    bl _render
    bl _open_out
    cmp w0, #0
    b.lt .Lrt_np
    mov w19, w0
    load_addr x1, _screen
    load_addr x2, _screen_len
    ldr w2, [x2]
    mov x0, x19
    bl _write
    mov x0, x19
    bl _close
.Lrt_np:
    // queue + voice snapshot, to confirm note-off reached the strings
    load_addr x0, _dbg_path
    bl _open_path
    cmp w0, #0
    b.lt .Lrt_nd
    mov w19, w0
    load_addr x1, _cmd_r
    mov w2, #8
    mov x0, x19
    bl _write
    mov x0, x19
    load_addr x1, _cmds
    mov w2, #64
    bl _write
    mov x0, x19
    load_addr x1, _voices
    mov w2, #384
    bl _write
    mov x0, x19
    bl _close
.Lrt_nd:
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

// x0 = path. Returns fd. Mode sits at [sp] because open is variadic.
.align 2
_open_path:
    sub sp, sp, #32
    stp x29, x30, [sp, #16]
    mov x8, #0x1A4
    str x8, [sp]
    movz w1, #0x0601
    bl _open
    ldp x29, x30, [sp, #16]
    add sp, sp, #32
    ret

.align 2
_open_out:
    stp x29, x30, [sp, #-16]!
    load_addr x0, _preview_path
    bl _open_path
    ldp x29, x30, [sp], #16
    ret

.align 2
_write_wav:
    stp x29, x30, [sp, #-64]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    load_addr x0, _cap_pos
    ldr w19, [x0]
    fmov s9, #0.0
    mov w20, #0
    load_addr x21, _capture
.Lpk:
    cmp w20, w19
    b.ge .Lpk_d
    ldr s0, [x21, w20, uxtw #2]
    fabs s0, s0
    fcmp s0, s9
    b.le .Lpk_n
    fmov s9, s0
.Lpk_n:
    add w20, w20, #1
    b .Lpk
.Lpk_d:
    load_addr x0, _wav_scale
    ldr s0, [x0]
    fmul s9, s9, s0
    fcvtns w8, s9
    sxtw x8, w8
    sub sp, sp, #16
    str x8, [sp]
    load_addr x0, _fmt_peak
    bl _printf
    add sp, sp, #16
    load_addr x8, _cb_count
    ldr w8, [x8]
    uxtw x8, w8
    sub sp, sp, #16
    str x8, [sp]
    load_addr x0, _fmt_cb
    bl _printf
    add sp, sp, #16
    load_addr x0, _wav_path
    bl _open_path
    cmp w0, #0
    b.lt .Lww_d
    mov w22, w0
    load_addr x0, _wavhdr
    load_addr x1, _wavbuf
    mov w2, #44
.Lww_cp:
    ldrb w3, [x0], #1
    strb w3, [x1], #1
    subs w2, w2, #1
    b.ne .Lww_cp
    lsl w0, w19, #1
    add w1, w0, #36
    load_addr x2, _wavbuf
    str w1, [x2, #4]
    str w0, [x2, #40]
    mov x0, x22
    load_addr x1, _wavbuf
    mov w2, #44
    bl _write
    mov w20, #0
.Lww_s:
    cmp w20, w19
    b.ge .Lww_close
    sub w21, w19, w20
    cmp w21, #2048
    b.le .Lww_n
    mov w21, #2048
.Lww_n:
    mov w23, #0
.Lww_f:
    cmp w23, w21
    b.ge .Lww_wr
    add w0, w20, w23
    load_addr x1, _capture
    ldr s0, [x1, w0, uxtw #2]
    load_addr x1, _wav_scale
    ldr s1, [x1]
    fmul s0, s0, s1
    fcvtns w0, s0
    movz w1, #0x7FFF
    cmp w0, w1
    b.le .Lww_hi
    mov w0, w1
.Lww_hi:
    movz w1, #0x8001
    movk w1, #0xFFFF, lsl #16       // -32767
    cmp w0, w1
    b.ge .Lww_lo
    mov w0, w1
.Lww_lo:
    load_addr x1, _wavbuf
    strh w0, [x1, w23, uxtw #1]
    add w23, w23, #1
    b .Lww_f
.Lww_wr:
    mov x0, x22
    load_addr x1, _wavbuf
    lsl w2, w21, #1
    bl _write
    add w20, w20, w21
    b .Lww_s
.Lww_close:
    mov x0, x22
    bl _close
    load_addr x0, _wav_path
    bl _puts
.Lww_d:
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

// ------------------------------------------------------------
// Constants
// ------------------------------------------------------------
.section __TEXT,__const
.align 3
_freqs:
    .double 130.8127826503
    .double 138.5913154884
    .double 146.8323839587
    .double 155.5634918610
    .double 164.8137784564
    .double 174.6141157165
    .double 184.9972113558
    .double 195.9977179909
    .double 207.6523487900
    .double 220.0000000000
    .double 233.0818807590
    .double 246.9416506281
    .double 261.6255653006
    .double 277.1826309769
    .double 293.6647679174
    .double 311.1269837221
    .double 329.6275569129
    .double 349.2282314330
    .double 369.9944227116
    .double 391.9954359817
    .double 415.3046975799
    .double 440.0000000000
    .double 466.1637615181
    .double 493.8833012561
    .double 523.2511306012
    .double 554.3652619537
    .double 587.3295358348
    .double 622.2539674442
    .double 659.2551138257
    .double 698.4564628660
    .double 739.9888454233
    .double 783.9908719635
_sr:
    .double 48000.0
.align 2
_two_pi_over:
    .float 0.0015339808
_inv32768:
    .float 0.000030517578125
_k_sine:
    .float 0.82
_k_sine2:
    .float 0.28
_k_sine3:
    .float 0.14
_k_noise:
    .float 0.10
_decay0:
    .float 0.99955
_decay_k:
    .float 0.000012
_rel_fast:
    .float 0.988
_rel_pedal:
    .float 0.99975
_lv_a:
    .float 0.9985
_lv_b:
    .float 0.0015
_silence:
    .float 0.0015
_hammer0:
    .float 0.95
_hammer_amp:
    .float 0.10
_hammer_decay:
    .float 0.86
_ham_tiny:
    .float 0.001
_ham_eps:
    .float 0.02
_master:
    .float 0.58
_c27:
    .float 27.0
_c9:
    .float 9.0
_hpR:
    .float 0.996
_lpA:
    .float 0.28
_big:
    .float 1000000.0
_meter_scale:
    .float 28.0
_meter_decay:
    .float 0.78
_wav_scale:
    .float 22000.0

_kc:
    .byte 6,1,7,2,8,9,5,11,4,45,38,46
    .byte 12,19,13,20,14,15,23,17,22,16,26,32
    .byte 34,25,31,29,35,33,24,30
_kn:
    .byte 0,1,2,3,4,5,6,7,8,9,10,11
    .byte 12,13,14,15,16,17,18,19,20,21,22,23
    .byte 24,25,26,27,28,29,30,31
_wnote:
    .byte 0,2,4,5,7,9,11,12,14,16,17,19,21,23,24,26,28,29,31
_wlet:
    .ascii "zxcvbnmqwertyuiop[]"
_bcol:
    .byte 3,7,15,19,23,31,35,43,47,51,59,63,71
_bnote:
    .byte 1,3,6,8,10,13,15,18,20,22,25,27,30
_blet:
    .ascii "sdghj2356790="
_names:
    .byte 'C','3',0,0
    .byte 'C','#','3',0
    .byte 'D','3',0,0
    .byte 'D','#','3',0
    .byte 'E','3',0,0
    .byte 'F','3',0,0
    .byte 'F','#','3',0
    .byte 'G','3',0,0
    .byte 'G','#','3',0
    .byte 'A','3',0,0
    .byte 'A','#','3',0
    .byte 'B','3',0,0
    .byte 'C','4',0,0
    .byte 'C','#','4',0
    .byte 'D','4',0,0
    .byte 'D','#','4',0
    .byte 'E','4',0,0
    .byte 'F','4',0,0
    .byte 'F','#','4',0
    .byte 'G','4',0,0
    .byte 'G','#','4',0
    .byte 'A','4',0,0
    .byte 'A','#','4',0
    .byte 'B','4',0,0
    .byte 'C','5',0,0
    .byte 'C','#','5',0
    .byte 'D','5',0,0
    .byte 'D','#','5',0
    .byte 'E','5',0,0
    .byte 'F','5',0,0
    .byte 'F','#','5',0
    .byte 'G','5',0,0
_apairs:
    .byte 'z',1, 'Z',1, 's',2, 'S',2, 'x',3, 'X',3, 'd',4, 'D',4
    .byte 'c',5, 'C',5, 'v',6, 'V',6, 'g',7, 'G',7, 'b',8, 'B',8
    .byte 'h',9, 'H',9, 'n',10,'N',10,'j',11,'J',11,'m',12,'M',12
    .byte 'q',13,'Q',13,'2',14,'w',15,'W',15,'3',16,'e',17,'E',17
    .byte 'r',18,'R',18,'5',19,'t',20,'T',20,'6',21,'y',22,'Y',22
    .byte '7',23,'u',24,'U',24,'i',25,'I',25,'9',26,'o',27,'O',27
    .byte '0',28,'p',29,'P',29,'[',30,'=',31,']',32
    .byte 0, 0

_block:
    .byte 0xE2, 0x96, 0x88, 0
_lblock:
    .byte 0xE2, 0x96, 0x84, 0

_home:
    .byte 27
    .asciz "[H"
_clr_eos:
    .byte 27
    .asciz "[J"
_enter_alt:
    .byte 27
    .asciz "[?1049h"
_hide_cur:
    .byte 27
    .asciz "[?25l"
_show_cur:
    .byte 27
    .asciz "[?25h"
_leave_alt:
    .byte 27
    .asciz "[?1049l"
_reset:
    .byte 27
    .asciz "[0m"
_title_c:
    .byte 27
    .asciz "[1;38;5;81m"
_dim_c:
    .byte 27
    .asciz "[2;38;5;245m"
_gold_c:
    .byte 27
    .asciz "[1;38;5;220m"
_green_c:
    .byte 27
    .asciz "[1;38;5;48m"
_fmt_color:
    .byte 27
    .ascii "[48;5;%dm"
    .byte 27
    .asciz "[38;5;%dm"
_title:
    .asciz "                         ASSEMBLY  PIANO"
_subtitle:
    .asciz "               hold keys to play  ·  Space = pedal  ·  ESC = quit"
_rule:
    .asciz "          --------------------------------------------------------------"
_play_lbl:
    .asciz "  Playing:"
_play_none:
    .asciz "  (press a key)"
_meter_lbl:
    .asciz "  Level   "
_ped_on:
    .asciz "  PEDAL ON   — notes keep ringing after release"
_ped_off_s:
    .asciz "  Pedal off  — hold Space for sustain"
_help:
    .asciz "  White: z x c v b n m   q w e r t y u   i o p [ ]      Black: s d g h j  2 3 5 6 7  9 0 ="
_msg_fail:
    .asciz "Could not start audio. Check Mac sound output, then try again."
_msg_bye:
    .asciz "\nPiano closed. Thanks for playing.\n"
_fmt_peak:
    .asciz "peak_x1000 %d\n"
_fmt_cb:
    .asciz "callbacks %d\n"
_wav_path:
    .asciz "/tmp/piano_test.wav"
_preview_path:
    .asciz "/tmp/piano_preview.txt"
_dbg_path:
    .asciz "/tmp/piano_dbg.bin"
.align 2
_wavhdr:
    .ascii "RIFF"
    .long 0
    .ascii "WAVE"
    .ascii "fmt "
    .long 16
    .short 1
    .short 1
    .long 48000
    .long 96000
    .short 2
    .short 16
    .ascii "data"
    .long 0

.section __DATA,__data
.align 3
_queue:
    .quad 0
_rng:
    .long 0x12345678
_cmd_r:
    .long 0
_cmd_w:
    .long 0
_hpx:
    .long 0
_hpy:
    .long 0
_lp:
    .long 0
_meter:
    .long 0
_cap_pos:
    .long 0
_cap_lim:
    .long 0
_cb_count:
    .long 0
_screen_len:
    .long 0
_term_active:
    .byte 0
_testmode:
    .byte 0
_cg_works:
    .byte 0
_quit:
    .byte 0
_pedal:
    .byte 0
_pedal_t:
    .byte 0

.section __DATA,__bss
.align 3
_tmpbuf:
    .zero 8
_ts:
    .zero 16
_asbd:
    .zero 48
_abuf:
    .zero 24
_told:
    .zero 80
_tnew:
    .zero 80
_held:
    .zero 32
_flash:
    .zero 32
_ascii:
    .zero 128
_rdbuf:
    .zero 64
_voices:
    .zero 384
_cmds:
    .zero 1024
_wavbuf:
    .zero 8192
_sine:
    .zero 16384
_vbuf:
    .zero 23040
_screen:
    .zero 32768
_capture:
    .zero 576000
