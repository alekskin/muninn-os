// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "platform:hal"

// Called by the CPU's IRQ entry, with IRQs masked. Returns true if a handler
// made a thread more important than the current one ready, or ended the
// current one's time slice: the IRQ entry then calls kernel_preempt instead of
// returning to the interrupted code.
@(export)
kernel_irq :: proc "c" () -> bool {
    in_interrupt = true
    hal.handle_interrupts()
    in_interrupt = false
    return slice_over || ready_levels >> u32(current.priority + 1) != 0
}

// True while interrupt handlers run, timer callbacks included.
@(private) in_interrupt: bool

// Called by the IRQ entry after kernel_irq returned true, on the interrupted
// thread's stack, IRQs still masked. Returns when that thread runs again.
@(export)
kernel_preempt :: proc "c" () {
    context = kernel_context()
    if slice_over {
        slice_over = false
        yield()
    } else {
        preempt()
    }
}
