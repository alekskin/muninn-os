// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * cpu.S: small CPU operations called from Odin (declared in cpu.odin and
 * thread.odin).
 * All follow the ARM calling convention: arguments in r0..., result in r0,
 * and r0-r3 and r12 may be changed freely.
 */

#include "psr.h"

    .arm

/*
 * void cpu_enable_mmu(Translation_Table *table)
 *
 * Switch to our translation table, and turn on the MMU and the caches.
 * Called once, with the MMU and caches off (as the boot loader leaves them)
 * and with table mapping the running code at its own address, so execution
 * simply carries on after the switch.
 */
    .section .text.cpu_enable_mmu, "ax"
    .global cpu_enable_mmu
cpu_enable_mmu:
    mov     r1, #0
    mcr     p15, 0, r1, c7, c7, 0  /* invalidate both caches: drop what's left in them */
    mcr     p15, 0, r1, c7, c10, 4 /* drain the write buffer */
    mcr     p15, 0, r1, c8, c7, 0  /* invalidate the TLB (the cache of translations) */

    mcr     p15, 0, r0, c2, c0, 0  /* translation table base = table */

    /*
     * Domain access control: 16 domains of 2 bits each. Every entry of ours
     * is in domain 0; 01 = "client": check each access against the entry's
     * permission bits.
     */
    mov     r1, #1
    mcr     p15, 0, r1, c3, c0, 0

    /*
     * The control register:
     *   M  MMU on
     *   C  data cache on, I instruction cache on (each region's own C bit
     *      still decides whether it is cached)
     *   S  with R clear: permission bits 00 mean read-only for us
     *   V  vectors at 0xFFFF0000 (map_vectors puts ours there)
     *   A  alignment checking: without it, ARMv5 silently returns rotated
     *      data on an unaligned load; with it, the access is a data abort we
     *      report. The compiler never emits unaligned accesses
     *      (+strict-align), so any that happens is a bug.
     */
    mrc     p15, 0, r0, c1, c0, 0
    bic     r0, r0, #CR_R
    ldr     r1, =(CR_M | CR_A | CR_C | CR_S | CR_I | CR_V)
    orr     r0, r0, r1
    mcr     p15, 0, r0, c1, c0, 0
    bx      lr

/*
 * Masking IRQ: the I bit of the status register (cpsr). FIQ stays masked; we
 * don't use it. ARMv5 has no single instruction for this, so: read cpsr,
 * change the bit, write back the control byte.
 *
 * void cpu_enable_interrupts(void)         unmask
 * u32  cpu_disable_interrupts(void)        mask; returns cpsr as it was before
 * void cpu_restore_interrupts(u32 state)   back to what disable returned
 */
    .section .text.cpu_enable_interrupts, "ax"
    .global cpu_enable_interrupts
cpu_enable_interrupts:
    mrs     r0, cpsr
    bic     r0, r0, #PSR_I
    msr     cpsr_c, r0
    bx      lr

    .section .text.cpu_disable_interrupts, "ax"
    .global cpu_disable_interrupts
cpu_disable_interrupts:
    mrs     r0, cpsr               /* the result: the old state */
    orr     r1, r0, #PSR_I
    msr     cpsr_c, r1
    bx      lr

    .section .text.cpu_restore_interrupts, "ax"
    .global cpu_restore_interrupts
cpu_restore_interrupts:
    msr     cpsr_c, r0
    bx      lr

/*
 * void cpu_wait_for_interrupt(void): the core sleeps until an interrupt
 * arrives (ARM926EJ-S manual, CP15 register c7; the value written should be
 * 0). If IRQ is unmasked, the interrupt is handled before this returns. If
 * it's masked, the core wakes up too, and the interrupt stays pending.
 */
    .section .text.cpu_wait_for_interrupt, "ax"
    .global cpu_wait_for_interrupt
cpu_wait_for_interrupt:
    mov     r0, #0
    mcr     p15, 0, r0, c7, c0, 4
    bx      lr

/*
 * void cpu_switch_context(uintptr *save_sp, uintptr new_sp)
 *
 * Stop running this thread and continue another one. The registers a called
 * procedure must preserve (r4-r11) and the return address (lr) go onto this
 * thread's stack, and the stack pointer is saved in *save_sp. Then the other
 * thread's stack pointer is loaded and its registers popped: the last one,
 * its saved lr, goes into pc, so the other thread returns from the
 * cpu_switch_context call it made earlier. r0-r3 and r12 need no saving: the
 * caller expects any call to change them.
 *
 * A new thread has never called this. Its stack is prepared by
 * initial_stack (thread.odin) in the same layout, with cpu_thread_entry as
 * the return address.
 */
    .section .text.cpu_switch_context, "ax"
    .global cpu_switch_context
cpu_switch_context:
    push    {r4-r11, lr}           /* 9 words */
    str     sp, [r0]
    mov     sp, r1
    pop     {r4-r11, pc}

/*
 * Where every new thread begins; r4 = its start procedure (initial_stack put
 * it there). lr still holds a return address of the previous thread. Nobody
 * called this thread, so clear it: a debugger's backtrace then ends here
 * instead of going on into the other thread.
 */
    .section .text.cpu_thread_entry, "ax"
    .global cpu_thread_entry
cpu_thread_entry:
    mov     lr, #0
    bx      r4

/* u32 cpu_control_register(void): CP15 c1, the control register. */
    .section .text.cpu_control_register, "ax"
    .global cpu_control_register
cpu_control_register:
    mrc     p15, 0, r0, c1, c0, 0
    bx      lr

/*
 * void cpu_spin(u32 count): count down to 0. A delay that needs no timer;
 * how long it takes depends on the clock speed and whether caches are on.
 */
    .section .text.cpu_spin, "ax"
    .global cpu_spin
cpu_spin:
    subs    r0, r0, #1
    bne     cpu_spin
    bx      lr
