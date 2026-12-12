// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * cpu.S: small CPU operations called from Odin (declared in cpu.odin).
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
 * void cpu_enable_interrupts(void), void cpu_disable_interrupts(void)
 *
 * Unmask or mask IRQ: the I bit of the status register (cpsr). FIQ stays
 * masked; we don't use it. ARMv5 has no single instruction for this, so:
 * read cpsr, change the bit, write back the control byte.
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
    mrs     r0, cpsr
    orr     r0, r0, #PSR_I
    msr     cpsr_c, r0
    bx      lr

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
