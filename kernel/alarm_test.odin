// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "base:intrinsics"

import "platform:hal"

// A 1 ms alarm that re-arms itself, counted for ALARM_TEST_SECONDS of clock
// time: the count must come out at 1000 per second.
ALARM_TEST_SECONDS :: #config(ALARM_TEST_SECONDS, 1)
ALARM_PERIOD_US    :: 1000
ALARM_TARGET       :: ALARM_TEST_SECONDS * 1_000_000 / ALARM_PERIOD_US
GIVE_UP_ROUNDS     :: 2_000_000_000 // about a minute or more on the device

alarm_test :: proc() {
	start := hal.clock_us()
	next_alarm = start + ALARM_PERIOD_US
	hal.set_alarm(ALARM_PERIOD_US, on_alarm)
	// Give up after a fixed number of rounds, far more than the test needs: if
	// no alarm ever comes, the run must still end (on the device: reboot).
	for rounds: u32 = 0; intrinsics.volatile_load(&alarm_count) < ALARM_TARGET && rounds < GIVE_UP_ROUNDS; rounds += 1 {}
	elapsed := hal.clock_us() - start

	print_uint(intrinsics.volatile_load(&alarm_count))
	print(" alarms in ")
	print_uint(elapsed)
	println(" us")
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
