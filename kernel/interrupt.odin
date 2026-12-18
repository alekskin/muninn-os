// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "platform:hal"

// Called by the CPU's IRQ entry, with IRQs masked. Returns to the interrupted code.
@(export)
kernel_irq :: proc "c" () {
    hal.handle_interrupts()
}
