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
 *   1. switch to SVC mode with IRQ and FIQ masked,
 *   2. point SP at our own stack (defined in the linker script),
 *   3. zero .bss (Odin, like C, expects zero-initialised globals there),
 *   4. call the Odin entry point kmain.
 *
 * We don't copy .data: the whole image is loaded straight into SDRAM, so
 * .data is already at its run address (load address == run address).
 *
 * Not done yet:
 *   - stacks for the IRQ/FIQ/abort/undefined modes
 *   - installing the vector table (vectors.S)
 *   - turning the MMU/caches off and back on our way
 */

/* CPSR mode bits and interrupt-mask bits (ARM ARM, "Program status registers"). */
.equ MODE_SVC, 0x13
.equ PSR_I,    0x80        /* 1 = IRQ masked */
.equ PSR_F,    0x40        /* 1 = FIQ masked */

    .arm
    .section .text.start, "ax"
    .global _start
_start:
    /* 1. SVC mode, IRQ+FIQ off. "msr cpsr_c" writes only the control byte. */
    msr     cpsr_c, #(MODE_SVC | PSR_I | PSR_F)

    /* 2. Our stack. Full-descending: SP starts at the top and grows down. */
    ldr     sp, =__stack_top

    /* 3. Zero .bss, one word at a time. The linker script aligns both ends to 4. */
    ldr     r0, =__bss_start
    ldr     r1, =__bss_end
    mov     r2, #0
1:  cmp     r0, r1
    strlo   r2, [r0], #4       /* store, then r0 += 4 (post-indexed) */
    blo     1b

    /* 4. Into Odin. kmain never returns; if it somehow does, park the CPU. */
    bl      kmain
hang:
    b       hang
