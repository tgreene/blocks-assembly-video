// BLOCKS - a sub-16K promo for Blocks.ai, for Apple M1 Pro / Liquid Retina XDR.
// Host: Cocoa window, Metal pipelines, AudioQueue and frame loop, all in ARM64 assembly.
#define TOTAL       3072000             // frames of audio (64 s @ 48 kHz)
#define INSTANCES   65536               // 32,768 blocks + their floor reflections
#ifndef START
#define START 0                         // debug: first second shown
#define STOP 64
#endif

.macro LEA r, s
    adrp    \r, \s@PAGE
    add     \r, \r, \s@PAGEOFF
.endm
.macro GOT r, s                         // address of an imported symbol
    adrp    \r, \s@GOTPAGE
    ldr     \r, [\r, \s@GOTPAGEOFF]
.endm
.macro CLS r, c
    GOT     \r, _OBJC_CLASS_$_\c
.endm
.macro MSG sel                          // the linker synthesises selector stubs
    bl      "_objc_msgSend$\sel"
.endm
.macro NEW c
    CLS     x0, \c
    bl      _objc_opt_new
.endm
.macro IMM r, v
    movz    \r, #((\v) & 0xffff)
    movk    \r, #((\v) >> 16), lsl #16
.endm
.macro NSSTR label, text                // constant NSString
    .section __TEXT,__cstring,cstring_literals
9:  .asciz  "\text"
8:
    .section __DATA,__data      // not __cfstring: ld would reorder our tables
    .p2align 3
\label:
    .quad   ___CFConstantStringClassReference, 0x7c8, 9b, 8b-9b-1
.endm

    NSSTR   fnA, "vq"
    NSSTR   fnB, "fs"
    NSSTR   fnC, "vp"
    NSSTR   fnD, "fp"
    NSSTR   fnE, "vq"
    NSSTR   fnF, "ps"
    .section __TEXT,__const
shader0:
    .incbin "build/shader.min.metal"
shader1:
    .byte   0
    .p2align 3
asbd:                                   // 48 kHz float32 stereo
    .double 48000
    .long   0x6c70636d, 9, 8, 1, 8, 2, 32, 0
ksize:  .double 190
words:  .asciz "Don’t replace your stack."
        .asciz "Connect it."
        .asciz "Give your agents a phone."
        .asciz "One network. Wherever your agents run."
        .asciz "Block bad actors."
        .asciz "Blocks.ai"
        .asciz "The smart network for your agent workflows."
        .asciz "Call data, devices, APIs, and people."
    .section __DATA,__data      // not __cfstring: ld would reorder our tables
source: .quad ___CFConstantStringClassReference, 0x7c8, shader0, shader1-shader0

.section __DATA,__objc_imageinfo,regular,no_dead_strip
        .long 0, 64                     // marks us as ObjC so dyld uniques our selectors

.zerofill __DATA,__bss,pipes,24,3
.zerofill __DATA,__bss,depthst,8,3
.zerofill __DATA,__bss,scenepass,8,3
.zerofill __DATA,__bss,queue,8,3        // AudioQueueRef
.zerofill __DATA,__bss,abuf,8,3
.zerofill __DATA,__bss,stamp,64,3
.zerofill __DATA,__bss,uni,16,3         // t, aspect, headroom, height
.zerofill __DATA,__bss,thread,8,3

.text
.p2align 2
audio_cb:
    ret

// Runs on its own core while Metal compiles: create the queue, synthesise the song into its buffer.
audio_thread:
    stp     x29, x30, [sp, #-16]!
    LEA     x0, asbd
    LEA     x1, audio_cb
    mov     x2, #0
    mov     x3, #0
    mov     x4, #0
    mov     x5, #0
    LEA     x6, queue
    bl      _AudioQueueNewOutput
    cbnz    w0, 1f
    LEA     x0, queue
    ldr     x0, [x0]
    IMM     w1, TOTAL*8
    LEA     x2, abuf
    bl      _AudioQueueAllocateBuffer
    cbnz    w0, 1f
    LEA     x0, abuf
    ldr     x0, [x0]
    IMM     w1, TOTAL*8
    str     w1, [x0, #16]
    ldr     x0, [x0, #8]
    bl      _synth
    LEA     x0, queue
    ldp     x0, x1, [x0]
    LEA     x1, abuf
    ldr     x1, [x1]
    mov     w2, #0
    mov     x3, #0
    bl      _AudioQueueEnqueueBuffer
1:  mov     x0, #0
    ldp     x29, x30, [sp], #16
    ret

// x0 = pixel format, x1 = width, x2 = height, x3 = mipmapped, x4 = storage mode -> x0 texture
make_texture:
    stp     x29, x30, [sp, #-32]!
    stp     x25, x4, [sp, #16]
    mov     x5, x3
    mov     x4, x2
    mov     x3, x1
    mov     x2, x0
    CLS     x0, MTLTextureDescriptor
    MSG     "texture2DDescriptorWithPixelFormat:width:height:mipmapped:"
    mov     x25, x0
    mov     w2, #5                      // shader read | render target
    MSG     "setUsage:"
    mov     x0, x25
    ldr     x2, [sp, #24]
    MSG     "setStorageMode:"
    mov     x0, x19
    mov     x2, x25
    MSG     "newTextureWithDescriptor:"
    ldp     x25, x4, [sp, #16]
    ldp     x29, x30, [sp], #32
    ret

// x0 = pixel format -> x0 memoryless 4x multisample texture matching the scene target (x21)
make_tile_texture:
    stp     x29, x30, [sp, #-32]!
    stp     x24, x25, [sp, #16]
    mov     x24, x0
    mov     x0, x21
    MSG     "height"
    mov     x4, x0
    mov     x2, x24
    mov     x3, #3024
    mov     x5, #0
    CLS     x0, MTLTextureDescriptor
    MSG     "texture2DDescriptorWithPixelFormat:width:height:mipmapped:"
    mov     x25, x0
    mov     x2, #4                      // 2D multisample
    MSG     "setTextureType:"
    mov     x0, x25
    mov     x2, #4
    MSG     "setSampleCount:"
    mov     x0, x25
    mov     x2, #4                      // render target
    MSG     "setUsage:"
    mov     x0, x25
    mov     x2, #3                      // memoryless
    MSG     "setStorageMode:"
    mov     x0, x19
    mov     x2, x25
    MSG     "newTextureWithDescriptor:"
    ldp     x24, x25, [sp, #16]
    ldp     x29, x30, [sp], #32
    ret

// x0 = command buffer, x1 = target texture, x2 = pipeline -> x0 encoder with uniforms bound
begin_pass:
    stp     x29, x30, [sp, #-48]!
    stp     x25, x26, [sp, #16]
    stp     x0, x2, [sp, #32]
    mov     x26, x1
    CLS     x0, MTLRenderPassDescriptor
    MSG     "renderPassDescriptor"
    mov     x25, x0
    MSG     "colorAttachments"
    mov     x2, #0
    MSG     "objectAtIndexedSubscript:"
    mov     x2, x26
    mov     x26, x0
    MSG     "setTexture:"
    mov     x0, x26
    mov     x2, #0                      // every pixel is overwritten: don't load
    MSG     "setLoadAction:"
    mov     x0, x26
    mov     x2, #1
    MSG     "setStoreAction:"
    ldr     x0, [sp, #32]
    mov     x2, x25
    MSG     "renderCommandEncoderWithDescriptor:"
    mov     x25, x0
    ldr     x2, [sp, #40]
    MSG     "setRenderPipelineState:"
    mov     x0, x25
    LEA     x2, uni
    mov     x3, #16
    mov     x4, #0
    MSG     "setFragmentBytes:length:atIndex:"
    mov     x0, x25
    ldp     x25, x26, [sp, #16]
    ldp     x29, x30, [sp], #48
    ret

.globl _main
_main:
    stp     x29, x30, [sp, #-16]!
    bl      _objc_autoreleasePoolPush
    LEA     x0, thread
    mov     x1, #0
    LEA     x2, audio_thread
    mov     x3, #0
    bl      _pthread_create

// ---- Metal device, library, three pipelines
    bl      _MTLCreateSystemDefaultDevice
    mov     x19, x0                     // x19 device
    MSG     "newCommandQueue"
    mov     x20, x0                     // x20 command queue
    mov     x0, x19
    LEA     x2, source
    mov     x3, #0
    mov     x4, #0
    MSG     "newLibraryWithSource:options:error:"
    mov     x21, x0
    LEA     x24, fnA
    LEA     x26, pipes
    mov     x27, #0
1:  NEW     MTLRenderPipelineDescriptor
    mov     x25, x0
    mov     x0, x21
    mov     x2, x24
    MSG     "newFunctionWithName:"
    mov     x2, x0
    mov     x0, x25
    MSG     "setVertexFunction:"
    mov     x0, x21
    add     x2, x24, #32
    MSG     "newFunctionWithName:"
    mov     x2, x0
    mov     x0, x25
    MSG     "setFragmentFunction:"
    mov     x0, x25
    MSG     "colorAttachments"
    mov     x2, #0
    MSG     "objectAtIndexedSubscript:"
    mov     x28, x0
    mov     x2, #115                    // RGBA16Float
    MSG     "setPixelFormat:"
    cmp     x27, #2
    b.eq    2f
    mov     x0, x25                     // scene pipelines: 4x MSAA + depth
    mov     x2, #4
    MSG     "setRasterSampleCount:"
    mov     x0, x25
    mov     x2, #252                    // Depth32Float
    MSG     "setDepthAttachmentPixelFormat:"
2:  mov     x0, x19
    mov     x2, x25
    mov     x3, #0
    MSG     "newRenderPipelineStateWithDescriptor:error:"
    str     x0, [x26, x27, lsl #3]
    add     x24, x24, #64
    add     x27, x27, #1
    cmp     x27, #3
    b.ne    1b

    NEW     MTLDepthStencilDescriptor
    mov     x25, x0
    mov     x2, #3                      // less-or-equal
    MSG     "setDepthCompareFunction:"
    mov     x0, x25
    mov     x2, #1
    MSG     "setDepthWriteEnabled:"
    mov     x0, x19
    mov     x2, x25
    MSG     "newDepthStencilStateWithDescriptor:"
    LEA     x8, depthst
    str     x0, [x8]

// ---- typeset eight lines into a 4096x4096 atlas: New York for copy, SF for the wordmark
    bl      _CGColorSpaceCreateDeviceGray
    mov     x5, x0
    mov     x0, #0
    mov     x1, #4096
    mov     x2, #4096
    mov     x3, #8
    mov     x4, #4096
    mov     x6, #0
    bl      _CGBitmapContextCreate
    mov     x24, x0
    mov     x2, x0
    mov     x3, #0
    CLS     x0, NSGraphicsContext
    MSG     "graphicsContextWithCGContext:flipped:"
    mov     x2, x0
    CLS     x0, NSGraphicsContext
    MSG     "setCurrentContext:"
    NEW     NSMutableDictionary
    mov     x25, x0
    CLS     x0, NSColor
    MSG     "whiteColor"
    mov     x2, x0
    GOT     x3, _NSForegroundColorAttributeName
    ldr     x3, [x3]
    mov     x0, x25
    MSG     "setObject:forKey:"
    LEA     x26, words
    mov     w27, #3840                  // centre of the top row
1:  LEA     x8, ksize
    ldr     d0, [x8]
    movi    d1, #0
    fmov    d2, #0.3125                 // semibold
    cmp     w27, #1280                  // the "Blocks.ai" row
    fcsel   d1, d2, d1, eq
    CLS     x0, NSFont
    MSG     "systemFontOfSize:weight:"
    cmp     w27, #1280
    b.eq    2f
    MSG     "fontDescriptor"
    GOT     x2, _NSFontDescriptorSystemDesignSerif
    ldr     x2, [x2]
    MSG     "fontDescriptorWithDesign:"
    mov     x2, x0
    LEA     x8, ksize
    ldr     d0, [x8]
    CLS     x0, NSFont
    MSG     "fontWithDescriptor:size:"
2:  mov     x2, x0
    GOT     x3, _NSFontAttributeName
    ldr     x3, [x3]
    mov     x0, x25
    MSG     "setObject:forKey:"
    CLS     x0, NSString
    mov     x2, x26
    MSG     "stringWithUTF8String:"
    mov     x28, x0
    mov     x2, x25
    MSG     "sizeWithAttributes:"
    fmov    d2, #0.5
    mov     w8, #2048
    scvtf   d3, w8
    scvtf   d4, w27
    fmsub   d0, d0, d2, d3
    fmsub   d1, d1, d2, d4
    mov     x0, x28
    mov     x2, x25
    MSG     "drawAtPoint:withAttributes:"
    mov     x0, x26
    bl      _strlen
    add     x26, x26, x0
    add     x26, x26, #1
    subs    w27, w27, #512
    b.gt    1b
    mov     x0, #10                     // R8Unorm
    mov     x1, #4096
    mov     x2, #4096
    mov     x3, #0
    mov     x4, #0
    bl      make_texture
    mov     x23, x0                     // x23 type atlas
    mov     x0, x24
    bl      _CGBitmapContextGetData
    mov     x4, x0
    sub     sp, sp, #48                 // MTLRegion {0,0,0, 1024,1024,1}
    stp     xzr, xzr, [sp]
    mov     x8, #4096
    stp     xzr, x8, [sp, #16]
    mov     x9, #1
    stp     x8, x9, [sp, #32]
    mov     x0, x23
    mov     x2, sp
    mov     x3, #0
    mov     x5, #4096
    MSG     "replaceRegion:mipmapLevel:withBytes:bytesPerRow:"
    add     sp, sp, #48

// ---- borderless window over the whole panel, notch included
    CLS     x0, NSApplication
    MSG     "sharedApplication"
    mov     x24, x0                     // x24 NSApp
    mov     x2, #0
    MSG     "setActivationPolicy:"
    mov     x0, x24
    MSG     "finishLaunching"
    mov     x0, x24
    mov     x2, #10                     // hide Dock + menu bar
    MSG     "setPresentationOptions:"
    CLS     x0, NSScreen
    MSG     "mainScreen"
    mov     x25, x0                     // x25 screen
    MSG     "frame"
    fmov    d8, d2                      // points
    fmov    d9, d3
    CLS     x0, NSWindow
    bl      _objc_alloc
    fmov    d2, d8
    fmov    d3, d9
    mov     x2, #0
    mov     x3, #2
    mov     x4, #0
    MSG     "initWithContentRect:styleMask:backing:defer:"
    mov     x26, x0
    mov     x2, #25
    MSG     "setLevel:"
    NEW     CAMetalLayer
    mov     x22, x0                     // x22 layer
    mov     x2, x19
    MSG     "setDevice:"
    mov     x0, x22
    mov     x2, #115
    MSG     "setPixelFormat:"
    mov     x0, x22
    mov     x2, #1                      // XDR: light up past SDR white
    MSG     "setWantsExtendedDynamicRangeContent:"
    GOT     x0, _kCGColorSpaceExtendedLinearDisplayP3
    ldr     x0, [x0]
    bl      _CGColorSpaceCreateWithName
    mov     x2, x0
    mov     x0, x22
    MSG     "setColorspace:"
    mov     w8, #3024                   // native panel pixels, whatever scaled mode is active
    scvtf   d0, w8
    fmul    d1, d9, d0
    fdiv    d1, d1, d8
    frintn  d1, d1
    mov     x0, x22
    MSG     "setDrawableSize:"
    mov     x0, x26
    MSG     "contentView"
    mov     x27, x0
    mov     x2, x22
    MSG     "setLayer:"
    mov     x0, x27
    mov     x2, #1
    MSG     "setWantsLayer:"
    mov     x0, x26
    mov     x2, #0
    MSG     "makeKeyAndOrderFront:"
    mov     x0, x24
    mov     x2, #1
    MSG     "activateIgnoringOtherApps:"
    CLS     x0, NSCursor
    MSG     "hide"

    // HDR scene target at native resolution, full mip chain for bloom
    mov     x0, #115
    mov     x1, #3024
    ucvtf   d0, x1
    fmul    d0, d0, d9
    fdiv    d0, d0, d8
    fcvtns  x2, d0
    fdiv    d8, d8, d9                  // aspect
    fcvt    s9, d0
    mov     x3, #1
    mov     x4, #2
    bl      make_texture
    mov     x21, x0                     // x21 scene texture

    // Scene pass: 4x colour + depth are memoryless, they only ever exist in GPU tile memory
    CLS     x0, MTLRenderPassDescriptor
    bl      _objc_opt_new
    LEA     x8, scenepass
    str     x0, [x8]
    mov     x26, x0
    MSG     "colorAttachments"
    mov     x2, #0
    MSG     "objectAtIndexedSubscript:"
    mov     x27, x0
    mov     x2, x21
    MSG     "setResolveTexture:"
    mov     x0, x27
    mov     x2, #2                      // multisample resolve
    MSG     "setStoreAction:"
    mov     x0, #115
    bl      make_tile_texture
    mov     x2, x0
    mov     x0, x27
    MSG     "setTexture:"
    mov     x0, x26
    MSG     "depthAttachment"
    mov     x27, x0
    mov     x2, #2                      // clear to 1.0
    MSG     "setLoadAction:"
    mov     x0, #252
    bl      make_tile_texture
    mov     x2, x0
    mov     x0, x27
    MSG     "setTexture:"
    LEA     x8, uni
    fcvt    s0, d8
    str     s0, [x8, #4]
    str     s9, [x8, #12]

    LEA     x0, thread
    ldr     x0, [x0]
    mov     x1, #0
    bl      _pthread_join
    LEA     x0, queue
    ldr     x0, [x0]
    mov     x1, #0
    bl      _AudioQueueStart
    bl      _CACurrentMediaTime
    fmov    d10, d0                     // d10 = host time of song start

// ---------------------------------------------------------------- frame loop
Lframe:
    bl      _objc_autoreleasePoolPush
    mov     x28, x0
Levents:
    mov     x0, x24
    mov     x2, #-1
    mov     x3, #0
    GOT     x4, _NSDefaultRunLoopMode
    ldr     x4, [x4]
    mov     x5, #1
    MSG     "nextEventMatchingMask:untilDate:inMode:dequeue:"
    cbz     x0, 1f
    mov     x26, x0
    MSG     "type"
    cmp     x0, #10                     // any key, or a click, quits
    b.eq    Lquit
    cmp     x0, #1
    b.eq    Lquit
    mov     x0, x24
    mov     x2, x26
    MSG     "sendEvent:"
    b       Levents

1:  // clock: smooth host time, continuously steered onto the audio device's own clock
    bl      _CACurrentMediaTime
    fsub    d11, d0, d10
    LEA     x0, queue
    ldr     x0, [x0]
    mov     x1, #0
    LEA     x2, stamp
    mov     x3, #0
    bl      _AudioQueueGetCurrentTime
    cbnz    w0, 2f
    LEA     x8, stamp
    ldr     d0, [x8]
    fcmp    d0, #0.0
    b.le    2f
    LEA     x8, asbd
    ldr     d1, [x8]
    fdiv    d0, d0, d1
    fsub    d0, d0, d11                 // error
    fabs    d1, d0
    fmov    d2, #0.125
    fcmp    d1, d2
    fmov    d2, #1.0                    // far off: snap
    fmov    d3, #0.125
    fmul    d3, d3, d3                  // close: glide 1/64 per frame
    fcsel   d2, d2, d3, gt
    fmul    d0, d0, d2
    fsub    d10, d10, d0
    fadd    d11, d11, d0
2:
#if START
    mov     w8, #START
    scvtf   d0, w8
    fadd    d11, d11, d0
#endif
    mov     w8, #STOP
    scvtf   d0, w8
    fcmp    d11, d0
    b.ge    Lquit
    fcvt    s0, d11
    LEA     x26, uni
    str     s0, [x26]
    mov     x0, x25                     // how far past white can the panel go right now?
    MSG     "maximumExtendedDynamicRangeColorComponentValue"
    fcvt    s0, d0
    fmov    s1, #1.0
    fmaxnm  s0, s0, s1
    fmov    s1, #5.0                    // plenty; 16x would be painful in a dark room
    fminnm  s0, s0, s1
    str     s0, [x26, #8]

    mov     x0, x22
    MSG     "nextDrawable"
    cbz     x0, Lpresented
    mov     x27, x0                     // x27 drawable
    mov     x0, x20
    MSG     "commandBuffer"
    mov     x26, x0                     // x26 command buffer

    // pass 1: backdrop, then every block and its reflection in one instanced draw
    LEA     x8, scenepass
    ldr     x2, [x8]
    MSG     "renderCommandEncoderWithDescriptor:"
    mov     x19, x0
    LEA     x8, depthst
    ldr     x2, [x8]
    MSG     "setDepthStencilState:"
    mov     x0, x19
    LEA     x2, uni
    mov     x3, #16
    mov     x4, #0
    MSG     "setVertexBytes:length:atIndex:"
    mov     x0, x19
    LEA     x2, uni
    mov     x3, #16
    mov     x4, #0
    MSG     "setFragmentBytes:length:atIndex:"
    mov     x0, x19
    LEA     x8, pipes
    ldr     x2, [x8]
    MSG     "setRenderPipelineState:"
    mov     x0, x19
    mov     x2, #3
    mov     x3, #0
    mov     x4, #3
    MSG     "drawPrimitives:vertexStart:vertexCount:"
    mov     x0, x19
    LEA     x8, pipes
    ldr     x2, [x8, #8]
    MSG     "setRenderPipelineState:"
    mov     x0, x19
    mov     x2, #3
    mov     x3, #0
    mov     x4, #18                     // the three faces that can be seen
    mov     x5, #INSTANCES
    MSG     "drawPrimitives:vertexStart:vertexCount:instanceCount:"
    mov     x0, x19
    MSG     "endEncoding"

    // pass 2: mip chain = bloom pyramid
    mov     x0, x26
    MSG     "blitCommandEncoder"
    mov     x19, x0
    mov     x2, x21
    MSG     "generateMipmapsForTexture:"
    mov     x0, x19
    MSG     "endEncoding"

    // pass 3: post-process to the native-resolution EDR drawable
    mov     x0, x27
    MSG     "texture"
    mov     x1, x0
    mov     x0, x26
    LEA     x8, pipes
    ldr     x2, [x8, #16]
    bl      begin_pass
    mov     x19, x0
    mov     x2, x21
    mov     x3, #0
    MSG     "setFragmentTexture:atIndex:"
    mov     x0, x19
    mov     x2, x23
    mov     x3, #1
    MSG     "setFragmentTexture:atIndex:"
    mov     x0, x19
    mov     x2, #3
    mov     x3, #0
    mov     x4, #3
    MSG     "drawPrimitives:vertexStart:vertexCount:"
    mov     x0, x19
    MSG     "endEncoding"
    mov     x0, x26
    mov     x2, x27
    MSG     "presentDrawable:"
    mov     x0, x26
    MSG     "commit"
#ifdef DEBUG
    bl      debug_frame
#endif
Lpresented:
    mov     x0, x28
    bl      _objc_autoreleasePoolPop
    b       Lframe

Lquit:
#ifdef DEBUG
    bl      debug_quit
#endif
    mov     w0, #0
    bl      _exit

#ifdef DEBUG
// per second: song time, frames shown, audio device frames, EDR headroom
.zerofill __DATA,__bss,dbg,16,3
.section __TEXT,__cstring,cstring_literals
dfmt: .asciz "t=%.2f fps=%.0f audio=%.2f edr=%.2f layer=%.0f\n"
.text
debug_frame:
    LEA     x8, dbg
    ldp     w9, w10, [x8]
    add     w9, w9, #1
    fcvtzu  w11, d11
    cmp     w11, w10
    csel    w12, wzr, w9, ne
    stp     w12, w11, [x8]
    b.ne    1f
    ret
1:  stp     x29, x30, [sp, #-16]!
    sub     sp, sp, #48
    str     d11, [sp]
    ucvtf   d0, w9
    str     d0, [sp, #8]
    LEA     x8, stamp
    ldr     d0, [x8]
    LEA     x8, asbd
    ldr     d1, [x8]
    fdiv    d0, d0, d1
    str     d0, [sp, #16]
    LEA     x8, uni
    ldr     s0, [x8, #8]
    fcvt    d0, s0
    str     d0, [sp, #24]
    mov     x0, x22
    MSG     "drawableSize"
    str     d0, [sp, #32]
    LEA     x0, dfmt
    bl      _printf
    mov     x0, #0
    bl      _fflush
    add     sp, sp, #48
    ldp     x29, x30, [sp], #16
    ret
debug_quit:
    ret
#endif
