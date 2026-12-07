// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * vectors.S: the exception vector table.
 *
 * The CPU fetches from address 0x00000000 (or 0xFFFF0000) on an exception,
 * so this table is useless where it sits until it is copied there.
 * It is written so it still works after copying: each entry loads PC from
 * the literal 8 words later ("ldr pc, [pc, #24]": PC reads as the entry's
 * address + 8, and 8 + 24 = 32 bytes = 8 words ahead), so the 16 words move
 * as one block and no branch offsets break.
 *
 * Until there are real handlers, every exception parks the CPU in its own
 * loop, so GDB shows which one fired.
 */

    .arm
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
