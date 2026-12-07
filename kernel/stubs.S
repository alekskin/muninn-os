// SPDX-License-Identifier: GPL-3.0-or-later
/*
 * stubs.S: placeholders that keep unwanted library code out of the image.
 *
 * The compiler emits stack-unwinding tables (used by C++-style exceptions), and
 * those tables name the routines below. Odin has no exceptions and the linker
 * script throws the tables away, but the linker still sees the names first and
 * would pull libgcc's whole unwinder (plus its own needs: abort, memcpy, ...)
 * into the image to satisfy them. Defining the names here prevents that.
 *
 * Nothing ever calls these. If something did, the CPU would park in the loop,
 * and GDB would show where.
 */

    .arm
    .section .text.stubs, "ax"
    .global __aeabi_unwind_cpp_pr0
    .global __aeabi_unwind_cpp_pr1
    .global __aeabi_unwind_cpp_pr2
__aeabi_unwind_cpp_pr0:
__aeabi_unwind_cpp_pr1:
__aeabi_unwind_cpp_pr2:
    b       .                  /* "." = this instruction's own address: loop forever */
