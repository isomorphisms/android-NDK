// Freestanding Linux caller only. Test the actual Android objects with
// pointers above the Word32 range and with x18 reserved by Android.
.text
.global _start
.type _start, %function
_start:
#ifdef CHECKS
    bl checks
#else
    adrp x0, camera
    add x0, x0, :lo12:camera
    adrp x1, camera_end
    add x1, x1, :lo12:camera_end
    sub w1, w1, w0
    lsr x9, x0, #32
    cbz x9, 3f
    bl replay
#endif
    mov x8, #93
    svc #0
3:  mov w0, #12
    mov x8, #93
    svc #0
.size _start, . - _start

.global write_all
.type write_all, %function
write_all:
    mov w3, w0
    mov w2, w2
    mov x8, #64
1:  mov w0, w3
    svc #0
    cmp x0, #0
    b.le 2f
    add x1, x1, x0
    subs x2, x2, x0
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret
.size write_all, . - write_all

#ifndef CHECKS
.section .rodata
.balign 4
camera:
    .incbin CLIP
camera_end:
#endif
.section .note.GNU-stack,"",%progbits
