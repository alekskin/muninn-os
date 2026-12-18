// SPDX-License-Identifier: GPL-3.0-or-later
package hal

import "base:intrinsics"

// The two interrupt controllers (ARM PL192 "VIC"), 32 lines each. We number
// the lines 0-63: VIC0's are 0-31, VIC1's are 32-63.

@(private) INTERRUPT_COUNT :: 64

Interrupt_Handler :: #type proc "contextless" ()

@(private) VIC0 :: 0x38E0_0000
@(private) VIC1 :: 0x38E0_1000

// Registers, relative to a VIC's base.
@(private) VIC_IRQ_STATUS       :: 0x000 // one bit per line: active and enabled
@(private) VIC_INT_SELECT       :: 0x00C // 1 = the line goes to FIQ, 0 = IRQ
@(private) VIC_INT_ENABLE       :: 0x010 // write 1s: enable those lines
@(private) VIC_INT_ENABLE_CLEAR :: 0x014 // write 1s: disable those lines
@(private) VIC_ADDRESS          :: 0xF00 // any write: end the "being served" state

// Every line off and routed to IRQ. The boot ROM may have left a line marked
// as being served, which would hold back lines of equal or lower priority;
// the write to VIC_ADDRESS ends that.
init_interrupts :: proc "contextless" () {
    for vic in ([2]uintptr{VIC0, VIC1}) {
        write32(vic + VIC_INT_ENABLE_CLEAR, 0xFFFF_FFFF)
        write32(vic + VIC_INT_SELECT, 0)
        write32(vic + VIC_ADDRESS, 0)
    }
}

// Call handler whenever interrupt line n (0-63) is active.
enable_interrupt :: proc "contextless" (n: int, handler: Interrupt_Handler) {
    assert_contextless(handler != nil, "interrupt handler is nil")
    handlers[n] = handler
    vic := uintptr(n < 32 ? VIC0 : VIC1)
    write32(vic + VIC_INT_ENABLE, 1 << u32(n % 32))
}

// Called on IRQ: run the handler of every active line. Each handler must make
// its device drop the line, or the IRQ comes straight back.
handle_interrupts :: proc "contextless" () {
    dispatch(read32(VIC0 + VIC_IRQ_STATUS), 0)
    dispatch(read32(VIC1 + VIC_IRQ_STATUS), 32)
}

// Visits only the set bits: 31 - clz is the number of the highest set bit.
@(private)
dispatch :: proc "contextless" (active: u32, first: int) {
    active := active
    for active != 0 {
        bit := 31 - intrinsics.count_leading_zeros(active)
        handlers[first + int(bit)]()
        active &~= 1 << bit // handled: clear it
    }
}

@(private) handlers: [INTERRUPT_COUNT]Interrupt_Handler
