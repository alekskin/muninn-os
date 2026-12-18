// SPDX-License-Identifier: GPL-3.0-or-later
package hal

import "base:intrinsics"

// Hardware registers must be accessed with volatile loads/stores, or the
// compiler may merge, reorder or drop the accesses.
read32 :: #force_inline proc "contextless" (addr: uintptr) -> u32 {
    return intrinsics.volatile_load((^u32)(addr))
}

write32 :: #force_inline proc "contextless" (addr: uintptr, value: u32) {
    intrinsics.volatile_store((^u32)(addr), value)
}
