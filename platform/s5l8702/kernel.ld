/* SPDX-License-Identifier: GPL-3.0-or-later */
/*
 * kernel.ld: where every piece of the kernel goes in memory.
 *
 * One layout for both targets: the image runs from SDRAM at 0x08000800.
 *  - Device (tethered DFU): the loader puts our image at 0x08000000 behind a
 *    0x800-byte IMG1 header and jumps to 0x08000800.
 *  - Emulator: loads the ELF at these same addresses and starts at _start.
 *
 * Layout, low to high addresses:
 *   .text    code (_start first), the vector table on its own 4 KB page
 *   .rodata  constants
 *            -- 4 KB boundary: everything above this line in the list is
 *               read-only once the MMU is on --
 *   .stack   the main stack; SP starts at __stack_top
 *   .data    initialised globals (already in place: load address == run address)
 *   .bss     zero-initialised globals (start.S clears them)
 *   .exception_stack, .irq_stack
 */

ENTRY(_start)

MEMORY
{
    /* 64 MB SDRAM at 0x08000000; the first 0x800 bytes are the IMG1 header. */
    SDRAM (rwx) : ORIGIN = 0x08000800, LENGTH = 64M - 0x800
}

STACK_SIZE = 16K;
EXCEPTION_STACK_SIZE = 1K;   /* shared by the fatal exception modes (start.S) */
IRQ_STACK_SIZE = 2K;

SECTIONS
{
    .text : {
        KEEP(*(.text.start))      /* must be first: execution starts here */
        . = ALIGN(4K);            /* the MMU maps this page at 0xFFFF0000 */
        KEEP(*(.text.vectors))    /* before the wildcard: the first matching line wins */
        *(.text .text.*)
    } > SDRAM

    .rodata : ALIGN(4) {
        *(.rodata .rodata.*)
        /*
         * Pages are 4 KB: the read-only part must end on a page boundary.
         * Align inside the section: outside, only the symbol would move, and
         * .data would still start right after the constants.
         */
        . = ALIGN(4K);
        __readonly_end = .;
    } > SDRAM

    /*
     * The main stack. Directly below it is read-only memory, so growing past
     * its end faults at once instead of overwriting globals.
     * NOLOAD: takes address space but needs no contents from the image file.
     * The AAPCS requires SP to be 8-byte aligned at every public call.
     */
    .stack (NOLOAD) : ALIGN(8) {
        __stack_bottom = .;
        . += STACK_SIZE;
        __stack_top = .;
    } > SDRAM

    .data : ALIGN(4) {
        *(.data .data.*)
    } > SDRAM

    .bss (NOLOAD) : ALIGN(4) {
        __bss_start = .;
        *(.bss .bss.* COMMON)
        . = ALIGN(4);
        __bss_end = .;
    } > SDRAM

    .exception_stack (NOLOAD) : ALIGN(8) {
        . += EXCEPTION_STACK_SIZE;
        __exception_stack_top = .;
    } > SDRAM

    .irq_stack (NOLOAD) : ALIGN(8) {
        . += IRQ_STACK_SIZE;
        __irq_stack_top = .;
    } > SDRAM

    /* Everything after the stacks is free SDRAM (a future heap / page frames). */
    __free_memory_start = .;

    /*
     * Stack-unwinding tables. Odin has no exceptions and we don't unwind
     * through the kernel, so drop them to keep the image small.
     */
    /DISCARD/ : {
        *(.ARM.exidx .ARM.exidx.* .ARM.extab .ARM.extab.*)
    }
}
