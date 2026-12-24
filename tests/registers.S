// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * registers.S: for the preemption test. Assembly, because only here can we
 * choose what each register holds.
 *
 * u32 test_registers_survive(u32 *stop)
 *
 * Fills r0-r12 and lr with known values and sets the flags N and C, then
 * checks every one of them, over and over, until *stop isn't 0. Returns 0 if
 * all checks passed, 1 as soon as one value has changed. Interrupts, and
 * thread switches from them, may come at any point and must change nothing.
 */
    .arm
    .section .text.test_registers_survive, "ax"
    .global test_registers_survive
test_registers_survive:
    push    {r4-r11, lr}
    push    {r0, r1}               /* stop at [sp]; r1 only keeps sp 8-byte aligned */
    mov     r0,  #0x01000000
    mov     r1,  #0x02000000
    mov     r2,  #0x03000000
    mov     r3,  #0x04000000
    mov     r4,  #0x05000000
    mov     r5,  #0x06000000
    mov     r6,  #0x07000000
    mov     r7,  #0x08000000
    mov     r8,  #0x09000000
    mov     r9,  #0x0A000000
    mov     r10, #0x0B000000
    mov     r11, #0x0C000000
    mov     lr,  #0x0E000000

1:  msr     cpsr_f, #0xA0000000    /* flags N and C set, Z and V clear */
    mov     r12, #0x0D000000       /* r12 is set here: the end of the loop needs it */
    nop                            /* a few instructions where nothing changes */
    nop
    nop
    nop
    bpl     9f                     /* N clear */
    beq     9f                     /* Z set */
    bcc     9f                     /* C clear */
    bvs     9f                     /* V set */
    teq     r0,  #0x01000000       /* the checks change the flags: fine, they're set again above */
    bne     9f
    teq     r1,  #0x02000000
    bne     9f
    teq     r2,  #0x03000000
    bne     9f
    teq     r3,  #0x04000000
    bne     9f
    teq     r4,  #0x05000000
    bne     9f
    teq     r5,  #0x06000000
    bne     9f
    teq     r6,  #0x07000000
    bne     9f
    teq     r7,  #0x08000000
    bne     9f
    teq     r8,  #0x09000000
    bne     9f
    teq     r9,  #0x0A000000
    bne     9f
    teq     r10, #0x0B000000
    bne     9f
    teq     r11, #0x0C000000
    bne     9f
    teq     r12, #0x0D000000
    bne     9f
    teq     lr,  #0x0E000000
    bne     9f
    ldr     r12, [sp]
    ldr     r12, [r12]             /* *stop */
    cmp     r12, #0
    beq     1b

    mov     r0, #0
    b       2f
9:  mov     r0, #1
2:  add     sp, sp, #8
    pop     {r4-r11, pc}
