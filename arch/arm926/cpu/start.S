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
 *   2. zero .bss (Odin, like C, expects zero-initialised globals there),
 *   3. call the Odin entry point kmain.
 *
 * Nothing else: no memory outside our image is written here, so diagnostic
 * code can look at the state we were started in. kmain installs the
 * exception vectors (cpu_install_vectors in cpu.S).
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
     * IRQ handlers return to the interrupted code, so IRQ mode has a stack
     * of its own. The other exceptions are fatal and share one small stack:
     * a fault inside an IRQ handler then can't overwrite the IRQ's frames.
     * SVC, where the kernel runs, comes last and gets the main stack.
     */
    msr     cpsr_c, #(MODE_ABT | PSR_I | PSR_F)
    ldr     sp, =__exception_stack_top
    msr     cpsr_c, #(MODE_UND | PSR_I | PSR_F)
    ldr     sp, =__exception_stack_top
    msr     cpsr_c, #(MODE_IRQ | PSR_I | PSR_F)
    ldr     sp, =__irq_stack_top
    msr     cpsr_c, #(MODE_FIQ | PSR_I | PSR_F)
    ldr     sp, =__exception_stack_top
    msr     cpsr_c, #(MODE_SVC | PSR_I | PSR_F)
    ldr     sp, =__stack_top

    /* 2. Zero .bss, one word at a time. The linker script aligns both ends to 4. */
    ldr     r0, =__bss_start
    ldr     r1, =__bss_end
    mov     r2, #0
1:  cmp     r0, r1
    strlo   r2, [r0], #4       /* store, then r0 += 4 (post-indexed) */
    blo     1b

    /* 3. Into Odin. kmain never returns; if it somehow does, park the CPU. */
    bl      kmain
hang:
    b       hang
