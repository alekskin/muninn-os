// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "arch:cpu"
import "platform:hal"

// Microseconds since startup. 64 bits: it never wraps.
// The hardware count has only 32 bits and wraps every 71 minutes. A wrap
// shows as the count being lower than at the previous call, so this must be
// called at least once per wrap.
now_us :: proc "contextless" () -> u64 {
    state := cpu.disable_interrupts()
    defer cpu.restore_interrupts(state)
    count := hal.clock_us()
    if count < last_count do wraps += 1
    last_count = count
    return u64(wraps) << 32 | u64(count)
}

@(private = "file") last_count: u32
@(private = "file") wraps:      u32 // how often the hardware count has wrapped
