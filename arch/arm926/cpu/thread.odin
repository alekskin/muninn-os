// SPDX-License-Identifier: GPL-3.0-or-later
package cpu

foreign _ {
	// cpu.S
	@(link_name = "cpu_switch_context")
	switch_context :: proc "c" (save_sp: ^uintptr, new_sp: uintptr) ---
}

// Prepares a new thread's stack as if the thread had called switch_context:
// r4-r11, then the return address. Its first switch "returns" into start.
// top must be 8-byte aligned; the returned value is the thread's saved sp.
initial_stack :: proc "contextless" (top: uintptr, start: proc "c" () -> !) -> uintptr {
	frame := ([^]u32)(top - SWITCH_FRAME_WORDS * 4)
	for i in 0 ..< SWITCH_FRAME_WORDS - 1 {
		frame[i] = 0 // r4-r11
	}
	frame[SWITCH_FRAME_WORDS - 1] = u32(uintptr(rawptr(start)))
	return uintptr(frame)
}

@(private) SWITCH_FRAME_WORDS :: 9 // what cpu_switch_context pushes
