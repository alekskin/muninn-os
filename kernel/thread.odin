// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "arch:cpu"

// The record and the stack are provided by the code that creates the thread.
// They must outlive the thread: global variables, never locals.
Thread :: struct {
    name:       string,
    entry:      proc(),
    state:      Thread_State,
    priority:   int,
    sp:         uintptr,       // saved stack pointer, while the thread isn't running
    guard:      [^]u32,        // the guard words at the bottom of its stack
    next:       ^Thread,       // the thread behind this one in its queue
    timer:      Timer,         // for sleep, and for waiting with a timeout
    waiting_in: ^Thread_Queue, // the wait queue it's blocked in, if any
    timed_out:  bool,          // its last wait ended by timeout
    slice_left: u64,           // what's left of its time slice, in µs
}

// Enough for a thread that does little, and for the report if it panics.
MIN_STACK_SIZE :: 1024

Thread_State :: enum {
    Unused,  // not created yet: what a global record starts as
    Ready,   // waiting for its turn
    Running,
    Blocked, // waiting to be woken: in a wait queue, or asleep
    Finished,
}

// The code running now (the boot flow) becomes the thread "main", on the
// boot stack. Also creates the idle thread.
init_threads :: proc() {
    main_thread = {name = "main", state = .Running, priority = PRIORITY_MAIN, slice_left = SLICE_US}
    main_thread.guard = place_guard(uintptr(&__stack_bottom))
    current = &main_thread

    thread_create(&idle_thread, "idle", PRIORITY_IDLE, idle_stack[:], run_idle)
}

// The new thread runs entry once its turn comes: at once if it's more important
// than the current thread. entry returning ends it.
thread_create :: proc(t: ^Thread, name: string, priority: int, stack: []u8, entry: proc()) {
    assert(t.state == .Unused, "thread already created")
    assert(len(stack) >= MIN_STACK_SIZE, "thread stack too small")
    assert(priority >= 0 && priority < PRIORITY_LEVELS, "priority must be 0 to 31")
    bottom := uintptr(raw_data(stack))
    top := (bottom + uintptr(len(stack))) &~ 7 // the calling convention wants sp 8-byte aligned

    t^ = {name = name, entry = entry, priority = priority}
    t.guard = place_guard(bottom)
    t.sp = cpu.initial_stack(top, thread_start)
    state := cpu.disable_interrupts()
    make_ready(t)
    cpu.restore_interrupts(state)
    preempt()
}

// Ends the running thread for good.
thread_exit :: proc() -> ! {
    _ = cpu.disable_interrupts() // this thread never gets to restore them
    current.state = .Finished
    run_next()
    panic("a finished thread ran again")
}

// Defined in the platform's kernel.ld. It has no contents: only take its address.
foreign _ {
    @(private = "file")
    __stack_bottom: u8
}

@(private = "file") main_thread: Thread
@(private = "file") idle_thread: Thread
@(private = "file") idle_stack:  [MIN_STACK_SIZE]u8

// A new thread's first switch leads here (see cpu.initial_stack).
@(private = "file")
thread_start :: proc "c" () -> ! {
    cpu.enable_interrupts() // the switch to here happened with them masked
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

@(private)
check_guard :: proc(t: ^Thread) {
    for i in 0 ..< GUARD_WORDS {
        if t.guard[i] != STACK_GUARD {
            print("stack overflow in thread ")
            println(t.name)
            panic("stack guard overwritten")
        }
    }
}
