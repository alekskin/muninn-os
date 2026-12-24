// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * vectors.S: the exception vector table and exception entry.
 *
 * The CPU fetches from address 0x00000000 (or 0xFFFF0000) on an exception.
 * We use 0xFFFF0000: the MMU maps that address to the page holding this
 * table (map_vectors in mmu.odin), so the table must start a 4 KB page; the
 * linker script places .text.vectors that way. The table is written so it
 * works at any address: each entry loads PC from the literal 8 words later
 * ("ldr pc, [pc, #24]": PC reads as the entry's address + 8, and 8 + 24 = 32
 * bytes = 8 words ahead), which holds the stub's absolute address.
 *
 * IRQ is handled and returns to the interrupted code, or switches to
 * another thread first (irq_entry). Every
 * other exception is fatal: its entry stub saves the interrupted registers
 * into an Exception_Frame on its mode's stack and calls the kernel's
 * exception handler, which reports and never returns.
 */

#include "psr.h"

/* Exception_Frame layout: must match arch/arm926/cpu/exception.odin. */
#define FRAME_SP     (13 * 4)  /* after r0-r12 */
#define FRAME_LR     (14 * 4)
#define FRAME_PC     (15 * 4)
#define FRAME_PSR    (16 * 4)
#define FRAME_FAR    (17 * 4)
#define FRAME_FSR    (18 * 4)
#define FRAME_SIZE   (20 * 4)  /* one padding word: keeps sp 8-byte aligned */

/* The Exception enum in exception.odin. */
#define EXC_RESET           0
#define EXC_UNDEFINED       1
#define EXC_SWI             2
#define EXC_PREFETCH_ABORT  3
#define EXC_DATA_ABORT      4
#define EXC_RESERVED        5
#define EXC_IRQ             6
#define EXC_FIQ             7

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
    .word   reset_entry
    .word   undefined_entry
    .word   swi_entry
    .word   prefetch_abort_entry
    .word   data_abort_entry
    .word   reserved_entry
    .word   irq_entry
    .word   fiq_entry

/*
 * One stub per exception. On entry lr holds a return address whose distance
 * to the instruction that caused the exception depends on the exception
 * (ARM ARM, "Exceptions"); the stub turns it into that instruction's address.
 * r0-r12 are saved first, before anything touches them.
 *
 * ENTRY name, kind, offset[, psr]
 * psr: where the interrupted code's status is; spsr unless given.
 */
.macro ENTRY name, kind, offset, psr=spsr
\name:
    sub     sp, sp, #FRAME_SIZE
    stmia   sp, {r0-r12}
    sub     r0, lr, #\offset
    mov     r1, #\kind
    mrs     r2, \psr
    b       exception_common
.endm

/*
 * A real reset never comes to reset_entry: it restarts the chip, boot ROM
 * first. It runs only when code jumps to the vector address itself, which is
 * unlikely (a call through a null pointer is a prefetch abort, as page 0 is
 * unmapped). That isn't an exception: the mode doesn't change, so the status
 * to report is the current one (cpsr), and lr is the caller's return
 * address, so lr - 4 is the call instruction.
 */
    ENTRY reset_entry,          EXC_RESET,          4, cpsr
    ENTRY undefined_entry,      EXC_UNDEFINED,      4
    ENTRY swi_entry,            EXC_SWI,            4
    ENTRY prefetch_abort_entry, EXC_PREFETCH_ABORT, 4
    ENTRY data_abort_entry,     EXC_DATA_ABORT,     8
    ENTRY reserved_entry,       EXC_RESERVED,       4
    ENTRY fiq_entry,            EXC_FIQ,            4

/*
 * IRQ: call the kernel's kernel_irq(), on the IRQ stack. The CPU has already
 * switched to IRQ mode, saved the interrupted status in spsr, and masked
 * IRQs (no nesting).
 *
 * Only r0-r3, r12 and lr need saving: by the calling convention, kernel_irq
 * gives r4-r11 back unchanged. lr is the IRQ mode's own, so the interrupted
 * code's lr is untouched; we save ours because the bl below overwrites it.
 *
 * On IRQ, lr is the interrupted instruction + 4 (the CPU had already
 * fetched ahead), so lr - 4 is where to resume.
 *
 * kernel_irq returns false in the usual case: resume the interrupted code as
 * if nothing happened. True means a handler made a more important thread
 * ready: go on at irq_switch.
 */
irq_entry:
    sub     lr, lr, #4
    push    {r0-r3, r12, lr}       /* 6 words: sp stays 8-byte aligned */
    bl      kernel_irq
    cmp     r0, #0
    bne     irq_switch
    pop     {r0-r3, r12, lr}
    movs    pc, lr                 /* return: pc = lr, and cpsr = spsr ("s") */

/*
 * Switch threads on the way out of an IRQ. The interrupted code is always a
 * thread: threads run in SVC mode, and nothing else runs with IRQs unmasked.
 *
 * Its state moves from the IRQ stack to its own stack, as an 8-word frame:
 *
 *     sp ->  cpsr  r0  r1  r2  r3  r12  lr  pc
 *
 * lr is SVC mode's (the thread's own), pc is where to resume. r4-r11 are
 * still in their registers: kernel_preempt keeps them by the calling
 * convention, and cpu_switch_context saves them like on any switch.
 *
 * Then, in SVC mode on the thread's stack, kernel_preempt() switches to the
 * more important thread. It returns when this thread is chosen again, still
 * with IRQs masked; the frame then puts everything back, the I bit included.
 */
irq_switch:
    mrs     r12, spsr              /* the thread's status (r12 is on the IRQ stack) */
    mov     r0, sp                 /* the 6 words saved above */
    add     sp, sp, #24            /* IRQ stack empty again; the words stay readable */
    msr     cpsr_c, #(MODE_SVC | PSR_I | PSR_F)

    sub     sp, sp, #32            /* the frame */
    str     r12, [sp]              /* cpsr */
    str     lr, [sp, #24]          /* the thread's lr, before the next line overwrites it */
    ldmia   r0, {r0-r3, r12, lr}   /* r0-r3, r12 as interrupted; lr = where to resume */
    stmib   sp, {r0-r3, r12}       /* "ib": from sp + 4 */
    str     lr, [sp, #28]          /* pc */

    /*
     * The calling convention wants sp 8-byte aligned at a call, but the
     * thread may have been interrupted with sp only 4-aligned. Round down,
     * and keep the frame's address (plus one padding word) to undo it.
     */
    mov     r0, sp
    bic     sp, sp, #7
    push    {r0, r1}
    // TODO: kernel_preempt checks whether thread needs preemption
    // here we already know it does, so that check is redundant
    bl      kernel_preempt 
    pop     {r0, r1}
    mov     sp, r0

    pop     {r0}
    msr     spsr_cxsf, r0          /* the thread's status, for the next line */
    ldmia   sp!, {r0-r3, r12, lr, pc}^   /* "^" with pc: also cpsr = spsr */

/*
 * r0 = address of the faulting instruction, r1 = Exception kind,
 * r2 = the interrupted code's status, sp = frame with r0-r12 filled in.
 */
exception_common:
    str     r0, [sp, #FRAME_PC]
    str     r2, [sp, #FRAME_PSR]

    /*
     * The interrupted code's sp and lr are banked: they belong to its mode,
     * not ours. Switch to that mode briefly (interrupts masked) to read them.
     * User mode can't be switched back from, so use System mode instead:
     * it shares User's registers.
     */
    and     r3, r2, #MODE_MASK
    cmp     r3, #MODE_USR
    moveq   r3, #MODE_SYS
    orr     r3, r3, #(PSR_I | PSR_F)
    mrs     r4, cpsr
    msr     cpsr_c, r3
    mov     r5, sp
    mov     r6, lr
    msr     cpsr_c, r4
    /*
     * Same mode as ours (a jump to 0, or a SWI from SVC mode): that sp is
     * our own, already lowered by the frame. Report the value before it.
     */
    eor     r3, r3, r4
    tst     r3, #MODE_MASK
    addeq   r5, r5, #FRAME_SIZE
    str     r5, [sp, #FRAME_SP]
    str     r6, [sp, #FRAME_LR]

    /* CP15 fault address and status: meaningful only for data aborts. */
    mrc     p15, 0, r5, c6, c0, 0
    mrc     p15, 0, r6, c5, c0, 0
    str     r5, [sp, #FRAME_FAR]
    str     r6, [sp, #FRAME_FSR]

    mov     r0, r1                 /* kind  */
    mov     r1, sp                 /* frame */
    bl      kernel_exception       /* never returns */
1:  b       1b
