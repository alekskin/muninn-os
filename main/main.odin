// SPDX-License-Identifier: GPL-3.0-or-later

// MuninnOS itself: the program that runs on the device.
package main

import "../kernel"
import "platform:hal"

// Entry from start.S.
@(export)
kmain :: proc "c" () -> ! {
    context = kernel.start()

    kernel.println("MuninnOS: hello")
    kernel.print("stack top: ")
    kernel.println_hex(uintptr(&__stack_top))
    kernel.print(".bss:      ")
    kernel.print_hex(u32(uintptr(&__bss_start)))
    kernel.print(" - ")
    kernel.println_hex(uintptr(&__bss_end))

    hal.halt(0)
}

// Defined in the platform's kernel.ld. They have no contents: only take their address.
foreign _ {
    __stack_top: u8
    __bss_start: u8
    __bss_end:   u8
}
