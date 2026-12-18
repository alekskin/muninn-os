// SPDX-License-Identifier: GPL-3.0-or-later
package cpu

foreign _ {
    // cpu.S
    @(link_name = "cpu_switch_context")
    switch_context :: proc "c" (save_sp: ^uintptr, new_sp: uintptr) ---
    @(private)
    cpu_thread_entry :: proc "c" () ---
}

// Prepares a new thread's stack as if the thread had called switch_context:
// r4-r11, then the return address. Its first switch "returns" into
// cpu_thread_entry, which jumps to the procedure in r4: start.
// top must be 8-byte aligned; the returned value is the thread's saved sp.
initial_stack :: proc "contextless" (top: uintptr, start: proc "c" () -> !) -> uintptr {
    frame := ([^]u32)(top - SWITCH_FRAME_WORDS * 4)
    frame[0] = u32(uintptr(rawptr(start))) // r4
    for i in 1 ..< SWITCH_FRAME_WORDS - 1 {
        frame[i] = 0 // r5-r11
    }
    frame[SWITCH_FRAME_WORDS - 1] = u32(uintptr(rawptr(cpu_thread_entry)))
    return uintptr(frame)
}

@(private) SWITCH_FRAME_WORDS :: 9 // what cpu_switch_context pushes
