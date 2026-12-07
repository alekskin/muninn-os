// SPDX-License-Identifier: GPL-3.0-or-later
package hal

import "arch:cpu"

// Emulator: exits with `code`. Device: parks the CPU, for now.
halt :: proc "contextless" (code: u32) -> ! {
	when SEMIHOSTING {
		cpu.semihost_exit(code)
	} else {
		for {}
	}
}
