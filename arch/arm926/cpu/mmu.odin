// SPDX-License-Identifier: GPL-3.0-or-later
package cpu

// The ARM926 MMU (ARMv5 "translation tables"). The first-level table has one
// entry per 1 MB of the address space: unmapped, a 1 MB section, or a pointer
// to a second-level table that splits that MB into 4 KB pages. All zero means
// unmapped, so a table in .bss starts out with nothing mapped.

SECTION_SIZE :: 1 << 20
PAGE_SIZE    :: 1 << 12
HIGH_VECTORS :: 0xFFFF_0000 // where the CPU takes exceptions once enable_mmu sets V

Translation_Table :: struct #align(16 * 1024) {
    entries: [4096]u32,
}

Page_Table :: struct #align(1024) {
    entries: [256]u32,
}

Memory_Type :: enum {
    Cached, // write-back: reads and writes go through the caches
    Device, // uncached, unbuffered: every access reaches the device at once, in order
}

Access :: enum {
    Read_Write,
    Read_Only,
}

foreign _ {
    // cpu.S
    @(link_name = "cpu_enable_mmu")
    enable_mmu :: proc "c" (table: ^Translation_Table) ---

    vector_table: u8 // vectors.S
}

// Map [virt, virt + size) to [phys, phys + size) in 1 MB sections.
// All three must be multiples of 1 MB.
map_sections :: proc "contextless" (table: ^Translation_Table, virt, phys, size: uintptr, type: Memory_Type, access: Access) {
    for offset: uintptr = 0; offset < size; offset += SECTION_SIZE {
        table.entries[(virt + offset) / SECTION_SIZE] =
            u32(phys + offset) | ap_bits(access) << 10 | DESCRIPTOR_BIT4 | cb_bits(type) | SECTION
    }
}

// Let the 1 MB at virt be described page by page, by pages.
use_page_table :: proc "contextless" (table: ^Translation_Table, virt: uintptr, pages: ^Page_Table) {
    table.entries[virt / SECTION_SIZE] = u32(uintptr(pages)) | DESCRIPTOR_BIT4 | COARSE_TABLE
}

// Map [virt, virt + size) to [phys, phys + size) in 4 KB pages. The range must
// lie within the 1 MB that pages describes; all three must be multiples of 4 KB.
map_pages :: proc "contextless" (pages: ^Page_Table, virt, phys, size: uintptr, type: Memory_Type, access: Access) {
    ap := ap_bits(access)
    for offset: uintptr = 0; offset < size; offset += PAGE_SIZE {
        // A 4 KB page has four 1 KB subpages, each with its own permission bits: all the same here.
        pages.entries[(virt + offset) % SECTION_SIZE / PAGE_SIZE] =
            u32(phys + offset) | ap << 10 | ap << 8 | ap << 6 | ap << 4 | cb_bits(type) | SMALL_PAGE
    }
}

// Map the vector table, read-only, at the high vector address. vectors.S puts
// it at the start of its own 4 KB page; pages describes the top MB.
map_vectors :: proc "contextless" (table: ^Translation_Table, pages: ^Page_Table) {
    use_page_table(table, HIGH_VECTORS, pages)
    map_pages(pages, HIGH_VECTORS, uintptr(&vector_table), PAGE_SIZE, .Cached, .Read_Only)
}

// Descriptor type, bits 1-0.
@(private) SECTION      :: 0b10 // in the first-level table
@(private) COARSE_TABLE :: 0b01 // in the first-level table: points to a Page_Table
@(private) SMALL_PAGE   :: 0b10 // in a Page_Table: a 4 KB page

// The ARM926 wants bit 4 of first-level entries set.
@(private) DESCRIPTOR_BIT4 :: 1 << 4

// The domain field (bits 8-5 of first-level entries) is left 0: everything is
// in domain 0, which enable_mmu sets to "client".

// Access permissions (AP), privileged modes only; user mode gets no access.
// With the control register's S bit set, AP = 00 means read-only.
@(private)
ap_bits :: proc "contextless" (access: Access) -> u32 {
    switch access {
    case .Read_Write: return 0b01
    case .Read_Only:  return 0b00
    }
    return 0
}

// C (bit 3) and B (bit 2).
@(private)
cb_bits :: proc "contextless" (type: Memory_Type) -> u32 {
    switch type {
    case .Cached: return 0b1100
    case .Device: return 0b0000
    }
    return 0
}
