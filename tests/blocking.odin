// SPDX-License-Identifier: GPL-3.0-or-later
package tests

import "base:intrinsics"

import "../kernel"
import "platform:hal"

WAKE_UPS :: 5000

// The waiter is more important than main, so it runs whenever it's ready and
// main yields. It must get no turn while it's blocked. Then an alarm handler
// wakes it WAKE_UPS times, at uneven moments, so also while main or the waiter
// is busy changing the queues: no wake-up may get lost.
blocking_test :: proc() {
    kernel.thread_create(&waiter, "waiter", kernel.PRIORITY_MAIN + 1, waiter_stack[:], run_waiter)
    assert(waiter.state == .Blocked, "the waiter didn't block")
    for _ in 0 ..< 100 {
        kernel.yield()
    }
    assert(rounds == 0, "a blocked thread ran")

    start := hal.clock_us()
    kernel.timer_start(&timer, 1, on_wake)
    for waiter.state != .Finished && hal.clock_us() - start < 1_000_000 {
        kernel.yield()
    }

    kernel.print("blocking: woken ")
    kernel.print_uint(intrinsics.volatile_load(&wakes))
    kernel.print(", ran ")
    kernel.print_uint(rounds)
    kernel.println()
    assert(waiter.state == .Finished, "the waiter didn't get all its wake-ups")
    assert(rounds == intrinsics.volatile_load(&wakes), "a wake-up got lost")
}

@(private = "file")
run_waiter :: proc() {
    for rounds < WAKE_UPS {
        for i in 0 ..< rounds % 101 { // so that alarms hit every part of block
            intrinsics.volatile_store(&spin, i)
        }
        kernel.block(&queue, kernel.FOREVER)
        rounds += 1
    }
}

@(private = "file")
on_wake :: proc "contextless" (t: ^kernel.Timer) {
    if kernel.wake_one(&queue) {
        wakes += 1
    }
    if wakes < WAKE_UPS {
        calls += 1
        kernel.timer_start(t, u64(1 + calls % 7), on_wake)
    }
}

@(private = "file") waiter:       kernel.Thread
@(private = "file") waiter_stack: [2048]u8
@(private = "file") queue:        kernel.Thread_Queue
@(private = "file") timer:        kernel.Timer
@(private = "file") rounds:       u32 // how often the waiter came back from block
@(private = "file") wakes, calls: u32
@(private = "file") spin:         u32
