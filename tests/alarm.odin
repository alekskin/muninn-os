// SPDX-License-Identifier: GPL-3.0-or-later
package tests

import "base:intrinsics"

import "../kernel"
import "arch:cpu"
import "platform:hal"

// A 1 ms alarm that re-arms itself, counted for ALARM_TEST_SECONDS of clock
// time: the count must come out at 1000 per second.
ALARM_TEST_SECONDS :: #config(ALARM_TEST_SECONDS, 1)
ALARM_PERIOD_US    :: 1000
ALARM_TARGET       :: ALARM_TEST_SECONDS * 1_000_000 / ALARM_PERIOD_US
ALARM_TOLERANCE_US :: 1000 // how late an alarm may be
GIVE_UP_ROUNDS     :: 2_000_000_000 // about a minute or more on the device

alarm_test :: proc() {
    start := hal.clock_us()
    next_alarm = start + ALARM_PERIOD_US
    hal.set_alarm(ALARM_PERIOD_US, on_alarm)
    // Give up after a fixed number of rounds, far more than the test needs: if
    // no alarm ever comes, the run must still end (on the device: reboot).
    for rounds: u32 = 0; intrinsics.volatile_load(&alarm_count) < ALARM_TARGET && rounds < GIVE_UP_ROUNDS; rounds += 1 {}
    elapsed := hal.clock_us() - start

    kernel.print_uint(intrinsics.volatile_load(&alarm_count))
    kernel.print(" alarms in ")
    kernel.print_uint(elapsed)
    kernel.println(" us")

    expected: u32 = ALARM_TARGET * ALARM_PERIOD_US
    assert(intrinsics.volatile_load(&alarm_count) == ALARM_TARGET, "wrong number of alarms")
    assert(elapsed >= expected, "alarms came too early")
    assert(elapsed < expected + ALARM_TOLERANCE_US, "alarms came too late")
}

@(private = "file") alarm_count: u32
@(private = "file") next_alarm:  u32

// Each deadline is the previous one + 1 ms, not "now + 1 ms": the time this
// handler takes then doesn't add up to drift.
@(private = "file")
on_alarm :: proc "contextless" () {
    count := intrinsics.volatile_load(&alarm_count) + 1
    intrinsics.volatile_store(&alarm_count, count)
    if count >= ALARM_TARGET {
        return // test done: don't re-arm
    }
    next_alarm += ALARM_PERIOD_US
    delay := i32(next_alarm - hal.clock_us())
    hal.set_alarm(u32(max(delay, 1)), on_alarm) // a deadline already passed: fire at once
}

REPLACED_ALARM_US :: 100
NEW_ALARM_US      :: 20_000

// Replaces an alarm that ran out while interrupts were masked. Only the new
// one may fire, and on time.
alarm_replace_test :: proc() {
    state := cpu.disable_interrupts()
    hal.set_alarm(REPLACED_ALARM_US, on_replace_alarm)
    start := hal.clock_us()
    for hal.clock_us() - start < 2 * REPLACED_ALARM_US {}

    start = hal.clock_us()
    hal.set_alarm(NEW_ALARM_US, on_replace_alarm)
    cpu.restore_interrupts(state)
    for hal.clock_us() - start < 2 * NEW_ALARM_US {}

    count := intrinsics.volatile_load(&fired_count)
    delay := intrinsics.volatile_load(&fired_at) - start
    kernel.print("replaced alarm: fired ")
    kernel.print_uint(count)
    kernel.print(" time(s), after ")
    kernel.print_uint(delay)
    kernel.println(" us")

    assert(count == 1, "the new alarm must fire exactly once")
    assert(delay >= NEW_ALARM_US, "the new alarm came too early")
    assert(delay < NEW_ALARM_US + ALARM_TOLERANCE_US, "the new alarm came too late")
}

@(private = "file") fired_count: u32
@(private = "file") fired_at:    u32

@(private = "file")
on_replace_alarm :: proc "contextless" () {
    intrinsics.volatile_store(&fired_count, intrinsics.volatile_load(&fired_count) + 1)
    intrinsics.volatile_store(&fired_at, hal.clock_us())
}
