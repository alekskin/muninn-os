// SPDX-License-Identifier: GPL-3.0-or-later

// Device probe: a tiny program, separate from the kernel, that answers one
// yes/no question about the state the device starts our code in. Its only
// output is the reboot: after a delay means yes, at once means no.
// Build with ./build.sh --probe <question>; questions in docs/TOOLCHAIN.md.
package probe

import "arch:cpu"
import "platform:hal"

PROBE       :: #config(PROBE, "")
PROBE_DELAY :: #config(PROBE_DELAY, 60_000_000) // cpu.spin count: ~15 s on the device after DFU

IRAM0 :: 0x2200_0000

// Entry from start.S, like the kernel's. Nothing has changed the state yet.
@(export)
kmain :: proc "c" () -> ! {
	yes: bool
	when PROBE == "baseline" {
		yes = false // reboots at once: the time to the Apple logo without any delay
	} else when PROBE == "calibrate" {
		yes = true // always delays: time it to learn how fast the CPU runs
	} else when PROBE == "mmu" {
		yes = cpu.control_register() & cpu.CR_MMU != 0
	} else when PROBE == "caches" {
		yes = cpu.control_register() & (cpu.CR_DCACHE | cpu.CR_ICACHE) != 0
	} else when PROBE == "address0" {
		yes = address0_is_iram0() // writes memory: only run when the MMU is off
	} else {
		#panic("unknown PROBE")
	}
	if yes {
		cpu.spin(PROBE_DELAY)
	}
	hal.reboot()
}

// vectors.S calls this name. The probe never installs vectors, but if an
// exception does reach it, rebooting is the right answer for a probe too.
@(export)
kernel_exception :: proc "c" (kind: cpu.Exception, frame: ^cpu.Exception_Frame) -> ! {
	hal.reboot()
}

// Is address 0 writable RAM, the same memory as IRAM0? Two different patterns,
// so a value that happened to be there already can't fool the test.
address0_is_iram0 :: proc "contextless" () -> bool {
	saved := hal.read32(0)
	defer hal.write32(0, saved)
	for pattern in ([2]u32{0x5A5A_A5A5, 0xA5A5_5A5A}) {
		hal.write32(0, pattern)
		if hal.read32(0) != pattern || hal.read32(IRAM0) != pattern {
			return false
		}
	}
	return true
}
