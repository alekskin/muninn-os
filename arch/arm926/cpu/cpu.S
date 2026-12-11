// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * cpu.S: small CPU operations called from Odin (declared in cpu.odin).
 * All follow the ARM calling convention: arguments in r0..., result in r0,
 * and r0-r3 and r12 may be changed freely.
 */

#include "psr.h"

    .arm

/*
 * void cpu_install_vectors(void)
 *
 * Copy the 16-word vector table (8 entries + 8 addresses, see vectors.S) to
 * address 0, and set the control register: low vectors (V = 0), so the CPU
 * takes exceptions from there, and alignment checking (A = 1). Without A,
 * ARMv5 silently returns rotated data on an unaligned load; with it, the
 * access raises a data abort we can report. The compiler never emits
 * unaligned accesses (+strict-align), so any that happens is a bug.
 *
 * Address 0 must be RAM for this to work. The emulator shows IRAM0 there,
 * but on the device after tethered DFU it isn't writable: the copy is
 * silently ignored, and exceptions still go to whatever is at address 0.
 * Mapping the vectors ourselves needs the MMU.
 */
    .section .text.cpu_install_vectors, "ax"
    .global cpu_install_vectors
cpu_install_vectors:
    push    {r4-r9}                /* callee-saved registers we borrow */
    ldr     r0, =vector_table
    mov     r1, #0
    ldmia   r0!, {r2-r9}
    stmia   r1!, {r2-r9}
    ldmia   r0!, {r2-r9}
    stmia   r1!, {r2-r9}
    pop     {r4-r9}

    mrc     p15, 0, r0, c1, c0, 0
    bic     r0, r0, #CR_V
    orr     r0, r0, #CR_A
    mcr     p15, 0, r0, c1, c0, 0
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
