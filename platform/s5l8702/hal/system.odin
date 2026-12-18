// SPDX-License-Identifier: GPL-3.0-or-later
package hal

import "arch:cpu"

@(private) WDTCON       :: 0x3C80_0000 // watchdog control
@(private) SWRCON       :: 0x3C50_0050 // software reset control
@(private) SWRCON_RESET :: 0xAA5

// Order verified on the device: watchdog off first, then the reset.
reboot :: proc "contextless" () -> ! {
    write32(WDTCON, 0)
    write32(SWRCON, SWRCON_RESET)
    for {}
}

// Emulator: exits with `code`. Device: reboots (the code is lost).
halt :: proc "contextless" (code: u32) -> ! {
    when SEMIHOSTING {
        cpu.semihost_exit(code)
    } else {
        reboot()
    }
}
