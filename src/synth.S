// BLOCKS - softsynth + sequencer + mixer in ARM64/NEON.   void synth(float *stereo_out)
// 120 BPM, 48 kHz: bar = 96000 frames, 16th = 6000 frames, song = 32 bars.
#define BAR    96000
#define TOTAL  (32*BAR)

.macro LEA r, s
    adrp    \r, \s@PAGE
    add     \r, \r, \s@PAGEOFF
.endm
.macro IMM r, v                         // 32-bit immediate
    movz    \r, #((\v) & 0xffff)
    movk    \r, #((\v) >> 16), lsl #16
.endm

// ---- instrument patch: amp atk dec rel | cut cenv cdec damp | osc ratio x4 | pan x4 | low band high | bus
.section __TEXT,__const
.p2align 4
pPad:   .float .030, 4.2e-5, 1, .99996,      .05, .13, .99999, .9,      1, 1.004, .9965, 2.003,  .5, .9, .1, .6,  1, 0, 0
        .long 0
pBass:  .float .20, .005, .9999, .9990,      .03, .27, .99965, .5,      1, 1.003, .5, .997,      .5, .6, .5, .4,  1, 0, 0
        .long 0
pArp:   .float .062, .01, .9997, .9997,      .08, .42, .9996, .45,      1, 1.005, .995, 2,       .8, .2, .7, .4,  1, 0, 0
        .long 0
pLead:  .float .085, .003, .99999, .99985,   .28, .3, .9999, .8,        1, 1.007, .993, .5,      .5, .95, .05, .5, 1, 0, 0
        .long 0
pSub:   .float .15, 3e-5, 1, .99995,         .02, .02, .99999, .9,      1, .5, 1.002, .5,        .5, .5, .6, .4,  1, 0, 0
        .long 0
pClap:  .float .42, .02, .9997, .9995,       .2, .1, .999, .5,          0, 0, 0, 0,              .8, .6, .2, .1,  0, 1, .15
        .long 1
pHat:   .float .15, .1, .9994, .9990,        .9, 0, 1, 1,               0, 0, 0, 0,              .7, .4, .3, .2,  0, 0, 1
        .long 1
pCrash: .float .16, .05, .99998, .99997,     .5, 0, 1, 1,               0, 0, 0, 0,              .9, .4, .1, .1,  0, .3, 1
        .long 0
pRise:  .float .10, 5.2e-6, 1, .999,         .02, .01, 1.00002, .35,    0, 0, 0, 0,              .9, .3, .1, .2,  0, 1, 0
        .long 0
pRing:  .float .085, .004, 1, .9988,         .30, 0, 1, .8,              1, 1.002, 2, 3,          .7, .3, .6, .4,  1, 0, 0
        .long 0
phase0: .float 0, .37, .71, .13

chords: .byte 59,62,66,69,35, 59,62,66,67,31, 57,62,64,66,38, 57,61,64,69,33     // Bm7  Gmaj7 Dadd9 A
        .byte 59,62,66,71,35, 59,62,67,71,31, 59,62,64,67,28, 57,61,64,67,33     // Bm   G     Em7   A7
        .byte 57,62,66,74,38                                                     // home: D major, on the logo
order:  .byte 0,1,2,3,4,5,6,7, 0,1,2,3,4,5,6,7, 4,1,6,7, 0,1,2,3,6,7, 2,1,6,7, 8,8
melody: // note,len16 pairs; 4 per bar
        .byte 78,6, 76,2, 74,4, 78,4,   79,6, 78,2, 74,4, 71,4
        .byte 81,6, 78,2, 74,4, 78,4,   76,6, 78,2, 76,4, 73,4
        .byte 74,6, 76,2, 78,4, 83,4,   83,6, 81,2, 79,4, 78,4
        .byte 79,6, 78,2, 76,4, 71,4,   73,6, 76,2, 81,4, 85,4
delays: .long 1447, 1913, 2339, 2777, 3203, 3671, 4127, 4649

.zerofill __DATA,__bss,busS,8,3
.zerofill __DATA,__bss,busD,8,3
.zerofill __DATA,__bss,fdn,262144,4                      // 8192 frames x 8 lines
.zerofill __DATA,__bss,echo,262144,4                     // 32768 stereo frames

.text
// ---- voice: x0 start frame, x1 gate frames, x2 patch, s0 midi note, s1 velocity, s2 filter scale
.p2align 2
voice:
    stp     x29, x30, [sp, #-64]!
    stp     x0, x1, [sp, #16]
    stp     x2, x19, [sp, #32]
    stp     s1, s2, [sp, #48]
    fmov    s3, #-9.0                   // note-69 = (note-9)-60
    fadd    s0, s0, s3
    fmov    s3, #12.0
    fdiv    s0, s0, s3
    fmov    s3, #5.0
    fsub    s0, s0, s3
    bl      _exp2f
    ldp     x0, x1, [sp, #16]
    ldp     x2, x19, [sp, #32]
    ldp     s1, s2, [sp, #48]
    IMM     w3, 0x3c162fc9              // 440/48000
    fmov    s3, w3
    fmul    s0, s0, s3
    ldp     q17, q19, [x2, #32]         // osc ratios, pan
    fmul    v17.4s, v17.4s, v0.s[0]     // phase increments
    fmov    v21.4s, #1.0
    fdiv    v18.4s, v21.4s, v17.4s
    rev64   v20.4s, v19.4s
    ext     v20.16b, v20.16b, v20.16b, #8
    ldp     s22, s23, [x2]
    ldp     s24, s25, [x2, #8]
    ldp     s26, s27, [x2, #16]
    ldp     s28, s29, [x2, #24]
    fmul    s22, s22, s1
    fmul    s26, s26, s2
    fmul    s27, s27, s2
    ldr     q5, [x2, #64]               // low/band/high mix + bus
    ldr     w9, [x2, #32]               // ratio 0 => noise source
    ldr     w5, [x2, #76]
    LEA     x4, busS
    ldr     x4, [x4, x5, lsl #3]
    add     x4, x4, x0, lsl #3
    IMM     w3, TOTAL
    subs    x3, x3, x0
    b.le    9f
    LEA     x6, phase0
    ldr     q16, [x6]
    movi    v30.2d, #0
    movi    v31.2d, #0
    movi    v6.2d, #0
    movi    v4.2d, #0
    fmov    s7, #1.0
    IMM     w6, 0x3f733333              // .95 cutoff ceiling
    ldr     q19, [x2, #48]
    dup     v3.4s, w6
    IMM     w6, 0x38d1b717              // 1e-4 silence
    add     x10, x0, #77
    movk    x10, #0x9e37, lsl #48
1:  cbz     w9, 2f
    fadd    v16.4s, v16.4s, v17.4s      // four PolyBLEP saws at once
    frintm  v0.4s, v16.4s
    fsub    v16.4s, v16.4s, v0.4s
    fadd    v0.4s, v16.4s, v16.4s
    fsub    v0.4s, v0.4s, v21.4s
    mov     v1.16b, v21.16b
    fmls    v1.4s, v16.4s, v18.4s
    fmax    v1.4s, v1.4s, v4.4s
    fmla    v0.4s, v1.4s, v1.4s
    fsub    v2.4s, v21.4s, v16.4s
    mov     v1.16b, v21.16b
    fmls    v1.4s, v2.4s, v18.4s
    fmax    v1.4s, v1.4s, v4.4s
    fmls    v0.4s, v1.4s, v1.4s
    b       3f
2:  eor     x10, x10, x10, lsl #13      // xorshift64 noise
    eor     x10, x10, x10, lsr #7
    eor     x10, x10, x10, lsl #17
    fmov    d0, x10
    ror     x11, x10, #23
    ins     v0.d[1], x11
    scvtf   v0.4s, v0.4s, #31
3:  fmul    v1.4s, v0.4s, v19.4s        // pan to L/R
    fmul    v2.4s, v0.4s, v20.4s
    faddp   v1.4s, v1.4s, v2.4s
    faddp   v1.4s, v1.4s, v1.4s
    fadd    s2, s26, s27                // stereo state-variable filter
    fmin    s2, s2, s3
    fmla    v30.2s, v31.2s, v2.s[0]
    fsub    v0.2s, v1.2s, v30.2s
    fmls    v0.2s, v31.2s, v29.s[0]
    fmla    v31.2s, v0.2s, v2.s[0]
    fmul    v0.2s, v0.2s, v5.s[2]
    fmla    v0.2s, v30.2s, v5.s[0]
    fmla    v0.2s, v31.2s, v5.s[1]
    fadd    s6, s6, s23                 // envelope
    fmin    s6, s6, s21
    fmul    s1, s6, s7
    fmul    s1, s1, s22
    ldr     d2, [x4]
    fmla    v2.2s, v0.2s, v1.s[0]
    str     d2, [x4], #8
    fmul    s27, s27, s28
    subs    x1, x1, #1
    fcsel   s1, s24, s25, gt
    fmul    s7, s7, s1
    fmov    s1, w6
    fcmp    s7, s1
    b.lt    9f
    subs    x3, x3, #1
    b.ne    1b
9:  ldp     x29, x30, [sp], #64
    ret

// ---- kick: x0 start frame, s0 decay per sample
kick:
    stp     x29, x30, [sp, #-80]!
    stp     x19, x20, [sp, #16]
    stp     d8, d9, [sp, #32]
    stp     d10, d11, [sp, #48]
    str     d12, [sp, #64]
    LEA     x19, busD
    ldr     x19, [x19]
    add     x19, x19, x0, lsl #3
    fmov    s8, s0
    fmov    s9, #1.0                    // amp
    fmov    s10, #1.0                   // pitch env
    movi    d11, #0                     // phase
    IMM     w20, 24000
1:  fmul    s1, s10, s10
    fmul    s1, s1, s1                  // e^4 term: click
    IMM     w1, 0x3d80adfd              // 480 Hz click
    fmov    s2, w1
    fmul    s1, s1, s2
    IMM     w1, 0x3ca0d97c              // 150 Hz sweep
    fmov    s2, w1
    fmadd   s1, s10, s2, s1
    IMM     w1, 0x3bc54f0c              // 46 Hz body
    fmov    s2, w1
    fadd    s1, s1, s2
    fadd    s11, s11, s1
    fmov    s0, s11
    bl      _sinf
    fmul    s0, s0, s9
    fmov    s1, #0.75
    fmul    s0, s0, s1
    ldr     d2, [x19]
    dup     v0.2s, v0.s[0]
    fadd    v2.2s, v2.2s, v0.2s
    str     d2, [x19], #8
    fmul    s9, s9, s8
    IMM     w1, 0x3f7fbe77              // pitch decay .999
    fmov    s1, w1
    fmul    s10, s10, s1
    subs    w20, w20, #1
    b.ne    1b
    ldp     x19, x20, [sp, #16]
    ldp     d8, d9, [sp, #32]
    ldp     d10, d11, [sp, #48]
    ldr     d12, [sp, #64]
    ldp     x29, x30, [sp], #80
    ret

// play patch: note in w0; frame = bar start (x21) + step (x22)*6000
.macro PLAY patch, gate
    scvtf   s0, w0
    IMM     w1, \gate
    LEA     x2, \patch
    bl      at_step
.endm
at_step:
    mov     w3, #6000
    madd    x0, x22, x3, x21
    b       voice
// skip to \l unless the current bar (x20) is set in a 32-bit mask
.macro INBARS lo, l
    movz    x9, #((\lo) & 0xffff)
    movk    x9, #((\lo) >> 16), lsl #16
    lsr     x9, x9, x20
    tbz     x9, #0, \l
.endm

.globl _synth
_synth:
    stp     x29, x30, [sp, #-112]!
    stp     x19, x20, [sp, #16]
    stp     x21, x22, [sp, #32]
    stp     x23, x24, [sp, #48]
    stp     x25, x26, [sp, #64]
    stp     d8, d9, [sp, #80]
    str     d10, [sp, #96]
    mov     x19, x0
    LEA     x24, busS
    mov     w23, #2
1:  IMM     w0, TOTAL+48000
    mov     w1, #8
    bl      _calloc
    str     x0, [x24], #8
    subs    w23, w23, #1
    b.ne    1b

    mov     x20, #0                     // bar
Lbar:
    IMM     w21, BAR
    mul     x21, x21, x20               // first frame of bar
    LEA     x25, order
    ldrb    w24, [x25, x20]             // chord number
    LEA     x25, chords
    add     x25, x25, x24
    add     x25, x25, x24, lsl #2
    LEA     x26, melody
    add     x26, x26, x24, lsl #3
    // filter automation: opens through the intro and the breakdown
    fmov    s8, #1.0
    fmov    s10, #0.125
    cmp     x20, #8
    b.ge    1f
    add     w0, w20, #2
    ucvtf   s8, w0
    fmul    s8, s8, s10
1:  sub     w0, w20, #16
    cmp     w0, #4
    b.hs    1f
    add     w0, w0, #2
    ucvtf   s8, w0
    fmov    s0, #0.25
    fmul    s8, s8, s0
1:  mov     x22, #0
    mov     w23, #0
Lpad:
    ldrb    w0, [x25, x23]
    fmov    s1, #1.0
    fmov    s2, s8
    PLAY    pPad, BAR
    add     w23, w23, #1
    cmp     w23, #4
    b.ne    Lpad

    INBARS  0xc00f00ff, 1f      // sub drone in the quiet parts
    ldrb    w0, [x25, #4]
    fmov    s1, #1.0
    fmov    s2, #1.0
    PLAY    pSub, BAR
1:  INBARS  0x44111100, 1f      // crash + boom on every section change
    fmov    s1, #1.0
    fmov    s2, #1.0
    PLAY    pCrash, 90000
    mov     x0, x21
    IMM     w1, 0x3f7ffc11              // slow-decay boom
    fmov    s0, w1
    bl      kick
1:  INBARS  0x01044440, 1f      // two-bar risers
    fmov    s1, #1.0
    fmov    s2, #1.0
    PLAY    pRise, 2*BAR
1:  INBARS  0x3ff0f000, Lstep    // lead, four notes per bar
    mov     x22, #0
    mov     w23, #4
2:  ldrb    w0, [x26], #1
    ldrb    w24, [x26], #1
    scvtf   s0, w0
    mov     w3, #5600
    mul     w1, w24, w3
    LEA     x2, pLead
    fmov    s1, #1.0
    fmov    s2, s8
    bl      at_step
    add     x22, x22, x24
    subs    w23, w23, #1
    b.ne    2b

    mov     x22, #0
Lstep:                                   // ---- sixteenth-note grid
    cmp     x22, #16
    b.hs    Lnextbar
    INBARS  0xfffcfffc, 1f      // arp: chord tones over a 3-step octave hop
    and     x0, x22, #3
    ldrb    w0, [x25, x0]
    add     w0, w0, #12
    mov     w1, #3
    udiv    w2, w22, w1
    msub    w2, w2, w1, w22
    add     w3, w0, #12
    cmp     w2, #0
    csel    w0, w3, w0, eq
    fmov    s1, #1.0
    fmov    s0, #0.625
    fcsel   s1, s1, s0, eq
    fmov    s2, s8
    PLAY    pArp, 4000
1:  INBARS  0x00070000, 1f           // "give your agents a phone": ring-ring, ring-ring
    mov     w1, #0x3cf                  // steps 0-3 and 6-9
    lsr     w1, w1, w22
    tbz     w1, #0, 1f
    tst     x22, #1
    mov     w0, #90
    mov     w1, #86
    csel    w0, w0, w1, eq
    fmov    s1, #1.0
    fmov    s2, #1.0
    PLAY    pRing, 5400
1:  INBARS  0x3ff0ff00, Lnodrum  // everything rhythmic
    tst     x22, #3
    b.ne    2f
    mov     w3, #6000
    madd    x0, x22, x3, x21
    IMM     w1, 0x3f7ff4dc              // .99983
    fmov    s0, w1
    bl      kick
    b       3f
2:  ldrb    w0, [x25, #4]               // rolling bass between kicks
    and     w1, w22, #7
    cmp     w1, #7
    add     w2, w0, #12
    csel    w0, w2, w0, eq
    fmov    s1, #1.0
    fmov    s2, #1.0
    PLAY    pBass, 4600
3:  INBARS  0x3ff0fc00, 4f      // clap on 2 and 4
    and     w0, w22, #7
    cmp     w0, #4
    b.ne    4f
    fmov    s1, #1.0
    fmov    s2, #1.0
    PLAY    pClap, 5000
4:  INBARS  0x3ff0fe00, Lnodrum  // hats: open off-beat, soft 16ths
    and     w0, w22, #3
    cmp     w0, #2
    fmov    s1, #1.0
    fmov    s0, #0.25
    fcsel   s1, s1, s0, eq
    fmov    s2, #1.0
    PLAY    pHat, 3000
Lnodrum:
    INBARS  0x00080080, 5f      // snare rolls into the drops
    ucvtf   s1, w22
    fmov    s0, #0.125
    fmul    s1, s1, s0
    fmov    s0, #0.25
    fmul    s1, s1, s0
    fmov    s2, #1.0
    PLAY    pClap, 3000
5:  add     x22, x22, #1
    b       Lstep
Lnextbar:
    add     x20, x20, #1
    cmp     x20, #32
    b.ne    Lbar

// ---------------------------------------------------------------- mixdown
// sidechain duck -> ping-pong echo (3/16) -> 8-line feedback delay network -> soft clip
    LEA     x0, busS
    ldp     x1, x2, [x0]
    LEA     x3, fdn
    LEA     x4, echo
    LEA     x5, delays
    mov     x6, #0
    IMM     w7, TOTAL
    movi    v24.2d, #0                  // damping state
    movi    v25.2d, #0
    IMM     w9, 0x3f5eb852              // .87 tank feedback
    dup     v26.4s, w9
    IMM     w9, 0x3ecccccd              // .4 damping
    dup     v27.4s, w9
    fmov    v28.2s, #1.0
    IMM     w12, BAR
    mov     w13, #24000
Lmix:
    ldr     d0, [x1], #8                // synth bus
    ldr     d1, [x2], #8                // drum bus
    udiv    w20, w6, w12
    INBARS  0x3ff0ff00, 1f
    udiv    w10, w6, w13
    msub    w10, w10, w13, w6
    ucvtf   s2, w10
    IMM     w10, 0x3895cbec             // 1/14000
    fmov    s3, w10
    fmul    s2, s2, s3
    fmov    s3, #0.1875
    fadd    s2, s2, s3
    fmin    s2, s2, s28
    fmul    v0.2s, v0.2s, v2.s[0]
1:  mov     w10, #18000
    sub     w10, w6, w10                // echo, channels swapped every repeat
    and     x10, x10, #32767
    ldr     d3, [x4, x10, lsl #3]
    rev64   v4.2s, v3.2s
    fmov    v5.2s, #0.4375
    fmul    v4.2s, v4.2s, v5.2s
    fmov    v5.2s, #0.3125
    fmla    v4.2s, v0.2s, v5.2s
    and     x10, x6, #32767
    str     d4, [x4, x10, lsl #3]
    fadd    v0.2s, v0.2s, v3.2s

    mov     x11, #0                     // gather the 8 delay taps
    sub     sp, sp, #32
2:  ldr     w10, [x5, x11, lsl #2]
    sub     w10, w6, w10
    and     x10, x10, #8191
    add     x14, x3, x10, lsl #5
    ldr     w15, [x14, x11, lsl #2]
    str     w15, [sp, x11, lsl #2]
    add     x11, x11, #1
    cmp     x11, #8
    b.ne    2b
    ldp     q4, q5, [sp], #32
    fsub    v6.4s, v4.4s, v24.4s        // one-pole damping
    fsub    v7.4s, v5.4s, v25.4s
    fmla    v24.4s, v6.4s, v27.4s
    fmla    v25.4s, v7.4s, v27.4s
    fadd    v6.4s, v24.4s, v25.4s       // Householder: x - sum/4
    faddp   v6.4s, v6.4s, v6.4s
    faddp   v6.4s, v6.4s, v6.4s
    fmov    v7.4s, #0.25
    fmul    v6.4s, v6.4s, v7.4s
    fsub    v16.4s, v24.4s, v6.4s
    fsub    v17.4s, v25.4s, v6.4s
    fmov    v7.2s, #0.125
    mov     v18.8b, v0.8b
    fmla    v18.2s, v1.2s, v7.2s        // a little drum room
    dup     v18.2d, v18.d[0]
    fmul    v16.4s, v16.4s, v26.4s
    fmul    v17.4s, v17.4s, v26.4s
    fadd    v16.4s, v16.4s, v18.4s
    fadd    v17.4s, v17.4s, v18.4s
    and     x10, x6, #8191
    add     x14, x3, x10, lsl #5
    stp     q16, q17, [x14]
    fsub    v4.4s, v4.4s, v5.4s         // wet = alternating taps, decorrelated
    ext     v5.16b, v4.16b, v4.16b, #8
    fsub    v4.2s, v4.2s, v5.2s
    fmov    v5.2s, #0.21875
    fmla    v0.2s, v4.2s, v5.2s
    fadd    v0.2s, v0.2s, v1.2s

    fmov    v5.2s, #1.25                // drive into x/sqrt(1+x^2)
    fmul    v0.2s, v0.2s, v5.2s
    mov     v2.8b, v28.8b
    fmla    v2.2s, v0.2s, v0.2s
    fsqrt   v2.2s, v2.2s
    fdiv    v0.2s, v0.2s, v2.2s
    IMM     w10, TOTAL-96000            // fade the last bar
    subs    w10, w7, w6
    ucvtf   s2, w10
    IMM     w10, 0x37aec33e             // 1/48000
    fmov    s3, w10
    fmul    s2, s2, s3
    fmin    s2, s2, s28
    fmul    v0.2s, v0.2s, v2.s[0]
    str     d0, [x19], #8
    add     x6, x6, #1
    cmp     x6, x7
    b.ne    Lmix

    ldp     x19, x20, [sp, #16]
    ldp     x21, x22, [sp, #32]
    ldp     x23, x24, [sp, #48]
    ldp     x25, x26, [sp, #64]
    ldp     d8, d9, [sp, #80]
    ldr     d10, [sp, #96]
    ldp     x29, x30, [sp], #112
    ret
.subsections_via_symbols
