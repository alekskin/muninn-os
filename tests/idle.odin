// SPDX-License-Identifier: GPL-3.0-or-later
package tests

import "base:intrinsics"

import "../kernel"
import "arch:cpu"
import "platform:hal"

SLEEP_US :: 20_000

// Waits for a 20 ms timer with the CPU asleep. It must wake up once, for the
// timer: if the CPU didn't sleep, the loop would go round thousands of times.
wait_for_interrupt_test :: proc() {
    start := hal.clock_us()
    kernel.timer_start(&timer, SLEEP_US, on_timer)
    wake_ups: u32
    for !intrinsics.volatile_load(&woken) {
        cpu.wait_for_interrupt()
        wake_ups += 1
    }
    elapsed := hal.clock_us() - start

    kernel.print("wait for interrupt: ")
    kernel.print_uint(wake_ups)
    kernel.print(" wake-up(s) in ")
    kernel.print_uint(elapsed)
    kernel.println(" us")
    assert(wake_ups == 1, "the CPU didn't sleep until the timer")
    assert(elapsed >= SLEEP_US, "the CPU woke up too early")
}

@(private = "file") timer: kernel.Timer
@(private = "file") woken: bool

@(private = "file")
on_timer :: proc "contextless" (t: ^kernel.Timer) {
    intrinsics.volatile_store(&woken, true)
}

// Ends main, the last thread, so only the idle thread is left. A timer must
// still fire, and it ends the run. So this has to be the last test.
idle_test :: proc() {
    kernel.timer_start(&timer, SLEEP_US, proc "contextless" (t: ^kernel.Timer) {
        kernel.println("idle: ok")
        kernel.println("all tests passed")
        hal.halt(0)
    })
    kernel.thread_exit()
}
