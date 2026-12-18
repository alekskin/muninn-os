// SPDX-License-Identifier: GPL-3.0-or-later
package hal

import "arch:cpu"

// Emulator builds only. Device builds pass -define:SEMIHOSTING=false.
SEMIHOSTING :: #config(SEMIHOSTING, true)

// Device builds have nowhere to send text yet.
console_write :: proc "contextless" (s: string) {
    when SEMIHOSTING {
        cpu.semihost_write(s)
    }
}
