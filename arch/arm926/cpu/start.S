// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * start.S: the first code that runs.
 *
 * On the device (tethered DFU) the loader jumps to the first byte of our image,
 * 0x08000800. In the emulator the ELF entry point (_start) is used. Either way,
 * _start must be the very first instruction in the image; the linker script puts
 * the .text.start section first to guarantee that.
 *
 * What we can assume on entry: almost nothing. The CPU is in some privileged
 * mode, interrupts may be enabled, and the stack pointer points somewhere we
 * didn't choose. So we:
 *   1. give each exception mode a stack, ending in SVC mode with IRQ and FIQ
 *      masked on our own main stack,
 *   2. install the exception vectors at address 0,
 *   3. turn on alignment checking,
 *   4. zero .bss (Odin, like C, expects zero-initialised globals there),
 *   5. call the Odin entry point kmain.
 *
 * We don't copy .data: the whole image is loaded straight into SDRAM, so
 * .data is already at its run address (load address == run address).
 *
 * Not done yet: turning the MMU/caches off and back on our way.
 */

#include "psr.h"

    .arm
    .section .text.start, "ax"
    .global _start
_start:
    /*
     * 1. Stacks. sp is banked: each mode has its own, so we visit each mode
     * to set it. "msr cpsr_c" writes only the control byte (mode + masks).
     * Until interrupts are used, every exception is fatal, so the exception
     * modes share one small stack (linker script). SVC, where the kernel
     * runs, comes last and gets the main stack.
     */
    msr     cpsr_c, #(MODE_ABT | PSR_I | PSR_F)
    ldr     sp, =__exception_stack_top
    msr     cpsr_c, #(MODE_UND | PSR_I | PSR_F)
    ldr     sp, =__exception_stack_top
    msr     cpsr_c, #(MODE_IRQ | PSR_I | PSR_F)
    ldr     sp, =__exception_stack_top
    msr     cpsr_c, #(MODE_FIQ | PSR_I | PSR_F)
    ldr     sp, =__exception_stack_top
    msr     cpsr_c, #(MODE_SVC | PSR_I | PSR_F)
    ldr     sp, =__stack_top

    /*
     * 2. Vectors. The CPU takes exceptions from address 0 when the V bit of
     * CP15 c1 is clear. Copy the 16-word table (8 entries + 8 addresses,
     * see vectors.S) there. Address 0 must be RAM for this to work: on this
     * chip it shows IRAM0 [emulator; device unverified].
     */
    ldr     r0, =vector_table
    mov     r1, #0
    ldmia   r0!, {r2-r9}
    stmia   r1!, {r2-r9}
    ldmia   r0!, {r2-r9}
    stmia   r1!, {r2-r9}

    /*
     * 3. Control register: low vectors (V = 0), and alignment checking
     * (A = 1). Without A, ARMv5 silently returns rotated data on an
     * unaligned load; with it, the access raises a data abort we can report.
     * The compiler never emits unaligned accesses (+strict-align), so any
     * that happens is a bug.
     */
    mrc     p15, 0, r0, c1, c0, 0
    bic     r0, r0, #CR_V
    orr     r0, r0, #CR_A
    mcr     p15, 0, r0, c1, c0, 0

    /* 4. Zero .bss, one word at a time. The linker script aligns both ends to 4. */
    ldr     r0, =__bss_start
    ldr     r1, =__bss_end
    mov     r2, #0
1:  cmp     r0, r1
    strlo   r2, [r0], #4       /* store, then r0 += 4 (post-indexed) */
    blo     1b

    /* 5. Into Odin. kmain never returns; if it somehow does, park the CPU. */
    bl      kmain
hang:
    b       hang
