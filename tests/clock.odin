// SPDX-License-Identifier: GPL-3.0-or-later
package tests

import "../kernel"
import "platform:hal"

// The 64-bit clock never goes backwards and keeps pace with the hardware count.
clock_test :: proc() {
    previous := kernel.now_us()
    for _ in 0 ..< 10_000 {
        now := kernel.now_us()
        assert(now >= previous, "the clock went backwards")
        previous = now
    }
    start := kernel.now_us()
    hw_start := hal.clock_us()
    for hal.clock_us() - hw_start < 10_000 {}
    elapsed := kernel.now_us() - start

    kernel.print("clock: 10 ms took ")
    kernel.print_uint(u32(elapsed))
    kernel.println(" us")
    assert(elapsed >= 10_000 && elapsed < 10_100, "the clock doesn't keep pace with the hardware")
}
