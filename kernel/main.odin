// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "base:intrinsics"
import "base:runtime"

// kmain is called from start.S with a valid stack, IRQs masked and .bss zeroed.
//
// It is `proc "c"` because assembly calls it: a "c" proc uses the plain ARM
// calling convention (AAPCS). A normal Odin proc also takes a hidden `context`
// argument (allocator, logger, ...), which assembly knows nothing about. So
// here we build a context and then call into ordinary Odin code.
@(export)
kmain :: proc "c" () -> ! {
	// Freestanding: no OS, so no heap yet. The build passes
	// -default-to-nil-allocator, so any accidental allocation returns nil
	// instead of crashing somewhere mysterious.
	context = runtime.default_context()
	main()
}

// heartbeat counts loop iterations so a debugger can see that we're alive.
heartbeat: u32

main :: proc() -> ! {
	for {
		// A plain `heartbeat += 1` gets optimised away: nothing in the
		// program reads heartbeat, so the store looks useless to the
		// compiler. A volatile store must be done, which is what we want for
		// anything an outside observer (GDB, or hardware) looks at.
		intrinsics.volatile_store(&heartbeat, intrinsics.volatile_load(&heartbeat) + 1)
	}
}
