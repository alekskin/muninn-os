// SPDX-License-Identifier: GPL-3.0-or-later
package cpu

foreign _ {
    // cpu.S
    @(link_name = "cpu_enable_interrupts")
    enable_interrupts :: proc "c" () ---
    // Returns the state before the call, for restore_interrupts. So a pair of
    // them also works inside code that has already masked interrupts.
    @(link_name = "cpu_disable_interrupts", require_results)
    disable_interrupts :: proc "c" () -> u32 ---
    @(link_name = "cpu_restore_interrupts")
    restore_interrupts :: proc "c" (state: u32) ---
    @(link_name = "cpu_wait_for_interrupt")
    wait_for_interrupt :: proc "c" () ---
    @(link_name = "cpu_control_register")
    control_register :: proc "c" () -> u32 ---
    @(link_name = "cpu_spin")
    spin :: proc "c" (count: u32) ---
}

// Bits of the control register (CP15 c1), also in psr.h.
CR_MMU          :: 1 << 0
CR_ALIGNMENT    :: 1 << 1
CR_DCACHE       :: 1 << 2
CR_ICACHE       :: 1 << 12
CR_HIGH_VECTORS :: 1 << 13
