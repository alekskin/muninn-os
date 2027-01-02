// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "arch:cpu"

// A counter of available units: acquire takes one, release gives one back. For
// "something happened" signals, e.g. from an interrupt handler to a thread,
// and for a fixed number of shared resources. A zero value has no units;
// start with {count = n} for n. The record belongs to the caller, like a thread's.
Semaphore :: struct {
    count:   int,
    waiters: Thread_Queue,
}

// Takes a unit, waiting for one at most timeout_us (FOREVER: no limit).
// Returns false if the time ran out without one.
semaphore_acquire :: proc(s: ^Semaphore, timeout_us: u64) -> bool {
    state := cpu.disable_interrupts()
    defer cpu.restore_interrupts(state)
    if s.count > 0 {
        s.count -= 1
        return true
    }
    return block(&s.waiters, timeout_us)
}

// Gives a unit back. If threads are waiting, the most important one gets it
// directly, so the count stays. Interrupt handlers may call this.
semaphore_release :: proc "contextless" (s: ^Semaphore) {
    state := cpu.disable_interrupts()
    defer cpu.restore_interrupts(state)
    if !wake_one(&s.waiters) do s.count += 1
}
