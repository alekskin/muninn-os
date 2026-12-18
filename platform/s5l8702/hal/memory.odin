// SPDX-License-Identifier: GPL-3.0-or-later
package hal

import "arch:cpu"

@(private) SDRAM_START       :: 0x0800_0000
@(private) SDRAM_SIZE        :: 64 * 1024 * 1024
@(private) PERIPHERALS_START :: 0x3800_0000
@(private) PERIPHERALS_SIZE  :: 128 * 1024 * 1024

#assert(PERIPHERALS_START >= SDRAM_START + SDRAM_SIZE, "SDRAM overlaps the peripherals")

// Set up the memory map and turn on the MMU and caches. Anything not mapped
// here faults when touched, including the first MB, so null pointers fault.
//   SDRAM        cached; code and constants (up to __readonly_end) read-only,
//                the rest read-write
//   peripherals  uncached, unbuffered
//   0xFFFF0000   the exception vectors, read-only
init_memory :: proc "contextless" () {
    // Whole MBs are sections. Only the MB where read-only ends and read-write
    // begins (the boundary MB) is split into 4 KB pages.
    readonly_end := uintptr(&__readonly_end)
    boundary     := readonly_end &~ (cpu.SECTION_SIZE - 1) // start of the boundary MB
    boundary_end := boundary + cpu.SECTION_SIZE
    sdram_end    := uintptr(SDRAM_START + SDRAM_SIZE)

    cpu.map_sections(&table, SDRAM_START, SDRAM_START, boundary - SDRAM_START, .Cached, .Read_Only)
    cpu.use_page_table(&table, boundary, &boundary_pages)
    cpu.map_pages(&boundary_pages, boundary, boundary, readonly_end - boundary, .Cached, .Read_Only)
    cpu.map_pages(&boundary_pages, readonly_end, readonly_end, boundary_end - readonly_end, .Cached, .Read_Write)
    cpu.map_sections(&table, boundary_end, boundary_end, sdram_end - boundary_end, .Cached, .Read_Write)

    cpu.map_sections(&table, PERIPHERALS_START, PERIPHERALS_START, PERIPHERALS_SIZE, .Device, .Read_Write)

    cpu.map_vectors(&table, &vector_pages)

    cpu.enable_mmu(&table)
}

@(private) table:          cpu.Translation_Table
@(private) boundary_pages: cpu.Page_Table
@(private) vector_pages:   cpu.Page_Table

// Defined in kernel.ld: the end of code and constants, on a 4 KB boundary.
foreign _ {
    __readonly_end: u8
}
