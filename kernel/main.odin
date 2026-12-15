// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "base:intrinsics"
import "base:runtime"

import "arch:cpu"
import "platform:hal"

// Entry from start.S. Assembly can't pass Odin's hidden `context`, so we build it here.
@(export)
kmain :: proc "c" () -> ! {
	hal.init_memory() // MMU, caches and exception vectors

	context = kernel_context()
	main()
}

// Odin's hidden `context`, for code that has no caller to pass one: kmain and
// the start of every thread.
kernel_context :: proc "contextless" () -> runtime.Context {
	c := runtime.default_context()
	c.assertion_failure_proc = assertion_failure
	c.random_generator = {} // its state is thread-local, which we don't support yet
	return c
}

// Defined in the platform's kernel.ld. They have no contents: only take their address.
foreign _ {
	__stack_top:    u8
	__stack_bottom: u8
	__bss_start: u8
	__bss_end:   u8
}

heartbeat: u32

main :: proc() -> ! {
	println("MuninnOS: hello")

	print("stack top: ")
	println_hex(uintptr(&__stack_top))
	print(".bss:      ")
	print_hex(u32(uintptr(&__bss_start)))
	print(" - ")
	println_hex(uintptr(&__bss_end))

	for _ in 0 ..< 1001 {
		// Volatile, so the loop isn't optimised away.
		intrinsics.volatile_store(&heartbeat, intrinsics.volatile_load(&heartbeat) + 1)
	}
	print("heartbeat: ")
	print_uint(intrinsics.volatile_load(&heartbeat))
	println()

	init_threads()
	hal.init_interrupts()
	hal.init_timers()
	cpu.enable_interrupts()
	alarm_test()
	alarm_replace_test()
	thread_test()

	fault_test()
	hal.halt(0)
}

println_hex :: proc "contextless" (v: uintptr) {
	print_hex(u32(v))
	println()
}
