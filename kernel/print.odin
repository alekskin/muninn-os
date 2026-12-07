// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

// All output goes through print. Device builds have nowhere to send it yet.
print :: proc "contextless" (s: string) {
	when SEMIHOSTING {
		semihost_write(s)
	}
}

println :: proc "contextless" (s := "") {
	print(s)
	print("\n")
}

print_hex :: proc "contextless" (v: u32) {
	digits := "0123456789abcdef" // a variable: constants can't be indexed at run time
	buf: [10]u8
	buf[0] = '0'
	buf[1] = 'x'
	for i in 0 ..< 8 {
		shift := u32(28 - 4 * i)
		buf[2 + i] = digits[(v >> shift) & 0xF]
	}
	print(string(buf[:]))
}

print_uint :: proc "contextless" (v: u32) {
	buf: [10]u8 // max u32 is 10 digits
	i := len(buf)
	n := v
	for {
		i -= 1
		buf[i] = '0' + u8(n % 10)
		n /= 10
		if n == 0 {
			break
		}
	}
	print(string(buf[i:]))
}

// Emulator: exits with `code`. Device: parks the CPU, for now.
halt :: proc "contextless" (code: u32) -> ! {
	when SEMIHOSTING {
		semihost_exit(code)
	} else {
		for {}
	}
}
