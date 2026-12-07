// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * semihosting.S: the one instruction Odin can't emit for us.
 *
 * Semihosting is a standard ARM convention for a program to ask a debugger or
 * emulator to do something on the host computer (print, exit, ...). The program
 * puts an operation number in r0 and a pointer to its arguments in r1, then
 * executes "swi 0x123456". The host spots that exact instruction, does the work,
 * puts a result in r0 and lets the program continue after the swi.
 *
 * Odin signature (see semihosting.odin):
 *     semihost_call :: proc "c" (op: u32, arg: rawptr) -> u32
 * With the "c" calling convention, op arrives in r0 and arg in r1, which is
 * exactly where semihosting wants them, and r0 is also the return value. So
 * the procedure is just the swi.
 *
 * Without a host listening (the real iPod), the swi is an ordinary software
 * interrupt: the CPU jumps to the SWI exception vector. We have no handler
 * there yet, so it would hang. Only call this in emulator builds.
 */

    .arm
    .section .text.semihost_call, "ax"
    .global semihost_call
semihost_call:
    /*
     * A real SWI exception, taken from SVC mode, overwrites lr with its own
     * return address, and we'd lose the way back to our caller. An emulator
     * doesn't take the exception, but saving lr makes this correct either way.
     * r4 is pushed only to keep sp 8-byte aligned (a calling-convention rule).
     */
    push    {r4, lr}
    swi     0x123456
    pop     {r4, pc}           /* restore r4, and lr straight into pc = return */
