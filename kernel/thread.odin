// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "arch:cpu"

// The record and the stack are provided by the code that creates the thread.
// They must outlive the thread: global variables, never locals. The kernel
// links every thread into one ring.
Thread :: struct {
	name:  string,
	entry: proc(),
	state: Thread_State,
	sp:    uintptr, // saved stack pointer, while the thread isn't running
	guard: [^]u32,  // the guard words at the bottom of its stack
	next:  ^Thread, // the ring of all threads, in the order they take turns
}

// Enough for a thread that does little, and for the report if it panics.
MIN_STACK_SIZE :: 1024

Thread_State :: enum {
	Unused, // not created yet: what a global record starts as
	Ready,  // waiting for its turn
	Running,
	Finished,
}

// The code running now (the boot flow) becomes the thread "main", on the
// boot stack.
init_threads :: proc() {
	main_thread = {name = "main", state = .Running}
	main_thread.guard = place_guard(uintptr(&__stack_bottom))
	main_thread.next = &main_thread
	current = &main_thread
}

// The new thread runs entry once its turn comes; entry returning ends it.
thread_create :: proc(t: ^Thread, name: string, stack: []u8, entry: proc()) {
	assert(t.state == .Unused, "thread already created")
	assert(len(stack) >= MIN_STACK_SIZE, "thread stack too small")
	bottom := uintptr(raw_data(stack))
	top := (bottom + uintptr(len(stack))) &~ 7 // the calling convention wants sp 8-byte aligned

	t^ = {name = name, entry = entry, state = .Ready}
	t.guard = place_guard(bottom)
	t.sp = cpu.initial_stack(top, thread_start)
	t.next = current.next // its turn comes right after the current thread
	current.next = t
}

// Gives the CPU to the next ready thread in the ring. Returns at once if there
// is none; otherwise when this thread's turn comes again.
yield :: proc() {
	check_guard(current)

	next := current.next
	for next != current && next.state != .Ready {
		next = next.next
	}
	if next == current {
		if current.state == .Finished {
			panic("no thread left to run")
		}
		return
	}

	previous := current
	if previous.state == .Running {
		previous.state = .Ready
	}
	next.state = .Running
	current = next
	cpu.switch_context(&previous.sp, next.sp)
}

// Ends the running thread for good.
thread_exit :: proc() -> ! {
	current.state = .Finished
	yield()
	panic("a finished thread ran again")
}

// Defined in the platform's kernel.ld. It has no contents: only take its address.
foreign _ {
	@(private = "file")
	__stack_bottom: u8
}

@(private = "file") main_thread: Thread
@(private = "file") current:     ^Thread

// A new thread's first switch leads here (see cpu.initial_stack).
@(private = "file")
thread_start :: proc "c" () -> ! {
	context = kernel_context()
	current.entry()
	thread_exit()
}

// A known pattern at the bottom of each stack. A stack that grows too deep
// overwrites it, and the next switch away from that thread notices.
@(private = "file") STACK_GUARD :: 0xDEAD_57AC
@(private = "file") GUARD_WORDS :: 4

@(private = "file")
place_guard :: proc(bottom: uintptr) -> [^]u32 {
	guard := ([^]u32)((bottom + 3) &~ 3) // u32 loads need 4-byte alignment
	for i in 0 ..< GUARD_WORDS {
		guard[i] = STACK_GUARD
	}
	return guard
}

@(private = "file")
check_guard :: proc(t: ^Thread) {
	for i in 0 ..< GUARD_WORDS {
		if t.guard[i] != STACK_GUARD {
			print("stack overflow in thread ")
			println(t.name)
			panic("stack guard overwritten")
		}
	}
}
