// SPDX-License-Identifier: GPL-3.0-or-later
package tests

import "base:intrinsics"

import "../kernel"
import "arch:cpu"
import "platform:hal"

// A masked section inside another one. The alarm runs out in the inner one; its
// interrupt must wait until the outer one ends.
interrupt_mask_test :: proc() {
    outer := cpu.disable_interrupts()
    inner := cpu.disable_interrupts()
    hal.set_alarm(100, on_mask_alarm)
    start := hal.clock_us()
    for hal.clock_us() - start < 200 {}
    cpu.restore_interrupts(inner)
    fired_early := intrinsics.volatile_load(&fired)
    cpu.restore_interrupts(outer)
    fired_after := intrinsics.volatile_load(&fired)

    assert(!fired_early, "the inner section unmasked interrupts")
    assert(fired_after, "the outer section didn't unmask interrupts")
    kernel.println("interrupt masking: ok")
}

@(private = "file") fired: bool

@(private = "file")
on_mask_alarm :: proc "contextless" () {
    intrinsics.volatile_store(&fired, true)
}
