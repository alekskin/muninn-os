// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

// Emulator only. Device builds pass -define:SEMIHOSTING=false.
SEMIHOSTING :: #config(SEMIHOSTING, true)

SYS_WRITE0                   :: 0x04
SYS_EXIT_EXTENDED            :: 0x20
ADP_STOPPED_APPLICATION_EXIT :: 0x20026

foreign _ {
	semihost_call :: proc "c" (op: u32, arg: rawptr) -> u32 --- // semihosting.S
}

semihost_write :: proc "contextless" (s: string) {
	// SYS_WRITE0 needs a 0-terminated string; Odin strings aren't.
	// Not core:strings: it needs `context`, and printing must work without one
	// (early boot, exception handlers). It would also add ~5 KB of code.
	buf: [64]u8 = ---
	rest := s
	for len(rest) > 0 {
		n := min(len(rest), len(buf) - 1)
		copy(buf[:n], rest[:n])
		buf[n] = 0
		semihost_call(SYS_WRITE0, &buf[0])
		rest = rest[n:]
	}
}

semihost_exit :: proc "contextless" (code: u32) -> ! {
	block := [2]u32{ADP_STOPPED_APPLICATION_EXIT, code}
	semihost_call(SYS_EXIT_EXTENDED, &block)
	for {}
}
