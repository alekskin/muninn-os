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
 * Not done yet (later tasks):
 *   - stacks for IRQ/FIQ/abort/undef modes        (M1-1, M1-3)
 *   - installing the vector table at address 0    (M1-1)
 *   - turning the MMU/caches off and back on our way (M1-2)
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


/*
 * The exception vector table.
 *
 * The CPU fetches from address 0x00000000 (or 0xFFFF0000) on an exception,
 * so this table is useless where it sits; M1-1 copies it to address 0.
 * It is written so it still works after copying: each entry loads PC from
 * the literal 8 words later ("ldr pc, [pc, #24]": PC reads as the entry's
 * address + 8, and 8 + 24 = 32 bytes = 8 words ahead), so the 16 words move
 * as one block and no branch offsets break.
 *
 * Until M1-1 gives them real handlers, every exception parks the CPU in its
 * own loop, so GDB shows which one fired.
 */
    .section .text.vectors, "ax"
    .balign 32
    .global vector_table
vector_table:
    ldr     pc, [pc, #24]      /* 0x00 reset                 */
    ldr     pc, [pc, #24]      /* 0x04 undefined instruction */
    ldr     pc, [pc, #24]      /* 0x08 SWI / SVC             */
    ldr     pc, [pc, #24]      /* 0x0C prefetch abort        */
    ldr     pc, [pc, #24]      /* 0x10 data abort            */
    ldr     pc, [pc, #24]      /* 0x14 reserved              */
    ldr     pc, [pc, #24]      /* 0x18 IRQ                   */
    ldr     pc, [pc, #24]      /* 0x1C FIQ                   */
    .word   _start
    .word   unhandled_undef
    .word   unhandled_swi
    .word   unhandled_prefetch_abort
    .word   unhandled_data_abort
    .word   unhandled_reserved
    .word   unhandled_irq
    .word   unhandled_fiq

unhandled_undef:          b unhandled_undef
unhandled_swi:            b unhandled_swi
unhandled_prefetch_abort: b unhandled_prefetch_abort
unhandled_data_abort:     b unhandled_data_abort
unhandled_reserved:       b unhandled_reserved
unhandled_irq:            b unhandled_irq
unhandled_fiq:            b unhandled_fiq
