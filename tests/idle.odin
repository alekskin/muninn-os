// SPDX-License-Identifier: GPL-3.0-or-later
package tests

import "base:intrinsics"

import "../kernel"
import "arch:cpu"
import "platform:hal"

SLEEP_US :: 20_000

// Waits for a 20 ms alarm with the CPU asleep. It must wake up once, for the
// alarm: if the CPU didn't sleep, the loop would go round thousands of times.
sleep_test :: proc() {
    start := hal.clock_us()
    hal.set_alarm(SLEEP_US, on_wake_alarm)
    wake_ups: u32
    for !intrinsics.volatile_load(&woken) {
        cpu.wait_for_interrupt()
        wake_ups += 1
    }
    elapsed := hal.clock_us() - start

    kernel.print("sleep: ")
    kernel.print_uint(wake_ups)
    kernel.print(" wake-up(s) in ")
    kernel.print_uint(elapsed)
    kernel.println(" us")
    assert(wake_ups == 1, "the CPU didn't sleep until the alarm")
    assert(elapsed >= SLEEP_US, "the CPU woke up too early")
}

@(private = "file") woken: bool

@(private = "file")
on_wake_alarm :: proc "contextless" () {
    intrinsics.volatile_store(&woken, true)
}

// Ends main, the last thread, so only the idle thread is left. An alarm must
// still be handled, and it ends the run. So this has to be the last test.
idle_test :: proc() {
    hal.set_alarm(SLEEP_US, proc "contextless" () {
        kernel.println("idle: ok")
        kernel.println("all tests passed")
        hal.halt(0)
    })
    kernel.thread_exit()
}
