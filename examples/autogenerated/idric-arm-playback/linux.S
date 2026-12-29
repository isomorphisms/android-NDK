.syntax unified
.arch armv7-a
.thumb
.text
.global _start
.type _start, %function
.thumb_func
_start:
#ifdef CHECKS
    bl checks
#else
    ldr r0, =camera
    ldr r1, =camera_end
    subs r1, r1, r0
    movs r2, #INTRA_ONLY
    bl replay
#endif
    movs r7, #1
    svc #0
.size _start, . - _start

.global write_all
.type write_all, %function
.thumb_func
write_all:
    push {r4, r7}
    mov r4, r0
    movs r7, #4
1:  mov r0, r4
    svc #0
    cmp r0, #0
    ble 2f
    adds r1, r1, r0
    subs r2, r2, r0
    bne 1b
    movs r0, #1
    pop {r4, r7}
    bx lr
2:  movs r0, #0
    pop {r4, r7}
    bx lr
.size write_all, . - write_all

#ifndef CHECKS
.section .rodata
.balign 4
camera:
    .incbin CLIP
camera_end:
#endif
.section .note.GNU-stack,"",%progbits
