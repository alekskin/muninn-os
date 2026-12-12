// SPDX-License-Identifier: GPL-3.0-or-later
package cpu

foreign _ {
	// cpu.S
	@(link_name = "cpu_enable_interrupts")
	enable_interrupts :: proc "c" () ---
	@(link_name = "cpu_disable_interrupts")
	disable_interrupts :: proc "c" () ---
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
