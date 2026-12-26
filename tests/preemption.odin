// SPDX-License-Identifier: GPL-3.0-or-later
package tests

import "base:intrinsics"

import "../kernel"
import "platform:hal"

PREEMPTIONS :: 2000
MAX_LATENCY_US :: 50

// Main keeps checking its registers and never yields. An alarm handler wakes a
// more important thread PREEMPTIONS times, at uneven moments: each time it
// must run at once, from the interrupt, and afterwards main must go on with
// every register as it was.
preemption_test :: proc() {
    kernel.thread_create(&urgent, "urgent", kernel.PRIORITY_MAIN + 1, urgent_stack[:], run_urgent)
    kernel.timer_start(&timer, 1, on_alarm)
    changed := test_registers_survive(&done)

    kernel.print("preemption: ")
    kernel.print_uint(runs)
    kernel.print(" runs, longest wait ")
    kernel.print_uint(longest_wait)
    kernel.print(" us, ")
    kernel.print("calls: ")
    kernel.print_uint(calls)
    kernel.println("")
    assert(changed == 0, "a register changed across a preemption")
    assert(longest_wait <= MAX_LATENCY_US, "a woken thread waited too long")
}

foreign _ {
    // registers.S
    @(private = "file")
    test_registers_survive :: proc "c" (stop: ^u32) -> u32 ---
}

@(private = "file")
run_urgent :: proc() {
    for runs < PREEMPTIONS {
        kernel.block(&queue, kernel.FOREVER)
        longest_wait = max(longest_wait, hal.clock_us() - woken_at)
        runs += 1
    }
    intrinsics.volatile_store(&done, 1)
}

@(private = "file")
on_alarm :: proc "contextless" (t: ^kernel.Timer) {
    woken_at = hal.clock_us()
    kernel.wake_one(&queue)
    if runs < PREEMPTIONS {
        calls += 1
        kernel.timer_start(t, u64(1 + calls % 7), on_alarm)
    }
}

@(private = "file") urgent:       kernel.Thread
@(private = "file") urgent_stack: [2048]u8
@(private = "file") queue:        kernel.Thread_Queue
@(private = "file") timer:        kernel.Timer
@(private = "file") runs:         u32 // how often urgent ran after being woken
@(private = "file") done:         u32 // set when urgent has run PREEMPTIONS times
@(private = "file") calls:        u32
@(private = "file") woken_at:     u32
@(private = "file") longest_wait: u32
