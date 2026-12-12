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

The only calls upwards are from assembly, by symbol name, into procedures the kernel exports:
`kmain` (after startup) and `kernel_exception(kind, frame)` (on any exception).

## `platform:hal`
| Procedure | Does |
|---|---|
| `console_write(s: string)` | Send text to the platform's console (may drop it if there is none) |
| `halt(code: u32) -> !` | End the run: in the emulator, exit with `code`; on the device, reboot |
| `reboot() -> !` | Reset the chip |
| `init_memory()` | Set up the memory map and turn on the MMU, caches and exception vectors. Called first in `kmain` |

Also provided by the platform folder:
- `mkimg1/` (S5L8702): host tool wrapping `kernel.bin` into the image format the boot loader expects.
- `probe/` (S5L8702): device probes, a separate tiny program built instead of the kernel
  (`./build.sh --probe <question>`, see `TOOLCHAIN.md`). Like the kernel, it exports `kmain`
  and `kernel_exception`.
- `kernel.ld`: the memory layout. Must define `__stack_top`, `__exception_stack_top`,
  `__bss_start`, `__bss_end`, and `__readonly_end` (end of code and constants, 4 KB-aligned);
  place the `.text.start` section first, and `.text.vectors` at the start of a 4 KB page.

## `arch:cpu`
What is true for any chip with this CPU core. Used by the platform's `hal`, and by the kernel
for CPU-only operations (later: interrupt masking, context switch).

| Name | Does |
|---|---|
| `_start` (assembly) | Entry point: stacks, `.bss`, then calls `kmain`. Writes nothing outside our image |
| `Translation_Table`, `Page_Table`, `Memory_Type`, `Access` | The MMU's tables (1 MB sections, 4 KB pages) and the attributes a mapping can have |
| `map_sections(...)`, `use_page_table(...)`, `map_pages(...)` | Fill in the tables |
| `map_vectors(table, pages)` | Map the exception vectors at `HIGH_VECTORS` |
| `enable_mmu(table)` | Turn on the MMU and caches with that table (on ARM926 also high vectors and alignment checking) |
| `control_register() -> u32`, `CR_*` | Read the CPU control register, and its bits |
| `spin(count: u32)` | Busy-wait by counting; the duration depends on clock speed and caches |
| `vector_table` (assembly) | Exception vectors; each entry saves an `Exception_Frame` and calls `kernel_exception` |
| `Exception`, `Exception_Frame` | The exception kinds and the registers saved on entry |
| `describe_fault(kind, frame) -> Fault` | A CPU-independent description of a fault (what, pc, address, reason, mode, registers) for the kernel to report |
| `semihost_write(s: string)` | Print through semihosting (emulator / debugger only) |
| `semihost_exit(code: u32) -> !` | Stop through semihosting with an exit code |

All procedures here are `"contextless"`: they must work before Odin's `context` exists and inside
exception handlers.
