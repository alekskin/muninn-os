# Porting: the CPU and platform interfaces

Common code (`kernel/`) never touches registers or CPU instructions directly. It calls two
packages, and the build decides which implementation each name means:

| Import | Folder | Chosen in `build.sh` by |
|---|---|---|
| `"arch:cpu"` | `arch/<ARCH>/cpu/` | `ARCH` (today: `arm926`) |
| `"platform:hal"` | `platform/<PLATFORM>/hal/` | `PLATFORM` (today: `s5l8702`) |

Supporting a new CPU or chip means a new folder that provides everything below. A missing or
mismatched procedure is a build error. Dependencies only point down: the kernel uses `hal` (chip
things) and `cpu` (CPU things); `hal` uses `cpu`; neither ever imports the kernel.

## `platform:hal`
| Procedure | Does |
|---|---|
| `console_write(s: string)` | Send text to the platform's console (may drop it if there is none) |
| `halt(code: u32) -> !` | End the run: in the emulator, exit with `code`; on the device, reboot |
| `reboot() -> !` | Reset the chip |

Also provided by the platform folder:
- `mkimg1/` (S5L8702): host tool wrapping `kernel.bin` into the image format the boot loader expects.
- `kernel.ld`: the memory layout. Must define `__stack_top`, `__bss_start`, `__bss_end` and place
  the `.text.start` section first.

## `arch:cpu`
What is true for any chip with this CPU core. Used by the platform's `hal`, and by the kernel
for CPU-only operations (later: interrupt masking, context switch).

| Name | Does |
|---|---|
| `_start` (assembly) | Entry point: CPU mode, stack, `.bss`, then calls `kmain` |
| `vector_table` (assembly) | Exception vectors, ready to be installed |
| `semihost_write(s: string)` | Print through semihosting (emulator / debugger only) |
| `semihost_exit(code: u32) -> !` | Stop through semihosting with an exit code |

All procedures here are `"contextless"`: they must work before Odin's `context` exists and inside
exception handlers.
