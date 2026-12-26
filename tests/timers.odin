// SPDX-License-Identifier: GPL-3.0-or-later
package tests

import "base:intrinsics"

import "../kernel"

// Timers started in mixed order fire in the order of their deadlines. A
// stopped timer never fires.
timer_test :: proc() {
    kernel.timer_start(&timers[0], 3000, on_timer) // c
    kernel.timer_start(&timers[1], 1000, on_timer) // a
    kernel.timer_start(&timers[2], 2000, on_timer) // b
    kernel.timer_start(&timers[3], 1500, on_timer) // stopped below
    assert(kernel.timer_stop(&timers[3]), "a pending timer wasn't stopped")
    assert(!kernel.timer_stop(&timers[3]), "a stopped timer was stopped again")

    start := kernel.now_us()
    for intrinsics.volatile_load(&fired) < 3 && kernel.now_us() - start < 10_000 {}
    for kernel.now_us() - start < 4000 {} // time for the stopped one to show up, if it fires

    order := string(order_buffer[:fired])
    kernel.print("timers: ")
    kernel.println(order)
    assert(order == "120", "timers fired in the wrong order, or a stopped one fired")
}

@(private = "file")
on_timer :: proc "contextless" (t: ^kernel.Timer) {
    index := (uintptr(t) - uintptr(&timers[0])) / size_of(kernel.Timer)
    if fired < len(order_buffer) {
        order_buffer[fired] = '0' + u8(index)
        intrinsics.volatile_store(&fired, fired + 1)
    }
}

@(private = "file") timers:       [4]kernel.Timer
@(private = "file") order_buffer: [4]u8
@(private = "file") fired:        int

// Main sleeps: the idle thread runs, and the timer wakes main on time.
sleep_test :: proc() {
    start := kernel.now_us()
    kernel.sleep(SLEEP_US)
    elapsed := kernel.now_us() - start

    kernel.print("sleep: 20 ms took ")
    kernel.print_uint(u32(elapsed))
    kernel.println(" us")
    assert(elapsed >= SLEEP_US, "woke up too early")
    assert(elapsed < SLEEP_US + 1000, "woke up too late")
}
