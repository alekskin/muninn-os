// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "base:intrinsics"

// Build with -define:FAULT_TEST=<name> to end the run with a deliberate fault.
FAULT_TEST :: #config(FAULT_TEST, "")

fault_test :: proc() {
	when FAULT_TEST == "trap" {
		intrinsics.trap() // compiles to an undefined instruction
	} else when FAULT_TEST == "prefetch" {
		intrinsics.debug_trap() // bkpt: a prefetch abort when no debugger catches it
	} else when FAULT_TEST == "alignment" {
		words := [2]u32{0x11223344, 0x55667788}
		p := (^u32)(uintptr(&words[0]) + 1)
		println_hex(uintptr(intrinsics.volatile_load(p)))
	} else when FAULT_TEST == "bounds" {
		a := [4]u8{1, 2, 3, 4}
		i := intrinsics.volatile_load(&heartbeat) // not known at compile time
		println_hex(uintptr(a[i]))
	} else when FAULT_TEST == "null_call" {
		f := intrinsics.volatile_load(&null_proc) // nil, but not known at compile time
		f()
	} else when FAULT_TEST == "odd_call" {
		// Calling an odd address switches the CPU to Thumb, which we never use.
		f := transmute(proc "c" ())(uintptr(&undefined_thumb) | 1)
		f()
	} else when FAULT_TEST == "null_read" {
		p := intrinsics.volatile_load(&null_pointer)
		println_hex(uintptr(intrinsics.volatile_load(p)))
	} else when FAULT_TEST == "write_code" {
		p := (^u32)(rawptr(fault_test)) // the first instruction of this procedure
		intrinsics.volatile_store(p, 0)
	} else when FAULT_TEST == "stack_overflow" {
		recurse(0)
	} else when FAULT_TEST == "assert" {
		count := intrinsics.volatile_load(&heartbeat)
		assert(count == 0, "heartbeat should be zero")
	} else when FAULT_TEST == "panic" {
		panic("deliberate panic")
	} else when FAULT_TEST != "" {
		#panic("unknown FAULT_TEST")
	}
}

null_proc: proc "c" ()
null_pointer: ^u32
undefined_thumb: u32 = 0xDE00_DE00 // two undefined Thumb instructions

// Never ends: every call takes more stack. The read after the call keeps the
// compiler from turning the recursion into a loop.
recurse :: proc(depth: u32) -> u32 {
	frame: [16]u32
	intrinsics.volatile_store(&frame[0], depth)
	return recurse(depth + 1) + intrinsics.volatile_load(&frame[0])
}
