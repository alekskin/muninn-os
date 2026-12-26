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

The kernel is a library. The programs built on it are `main/` (the OS itself) and `tests/`.

The only calls upwards are from assembly, by symbol name: `kmain` (after startup), which the
program exports, and three procedures the kernel exports: `kernel_irq() -> bool` (on IRQ; true
means "switch threads before returning"), `kernel_preempt()` (then called on the interrupted
thread's stack; returns when that thread runs again) and `kernel_exception(kind, frame)` (on any
other exception).

## `platform:hal`
| Procedure | Does |
|---|---|
| `console_write(s: string)` | Send text to the platform's console (may drop it if there is none) |
| `halt(code: u32) -> !` | End the run: in the emulator, exit with `code`; on the device, reboot |
| `reboot() -> !` | Reset the chip |
| `init_interrupts()` | All interrupt lines off, routed to IRQ |
| `enable_interrupt(n, handler)` | Call `handler` from the IRQ whenever interrupt line `n` is active |
| `handle_interrupts()` | Run the handlers of all active lines (called by `kernel_irq`) |
| `init_timers()` | Start the microsecond clock and prepare the alarm |
| `clock_us() -> u32` | Microseconds since `init_timers` (wraps after about 71 minutes) |
| `set_alarm(delay_us, handler)` | Call `handler` once, `delay_us` microseconds from now, from the IRQ. Must fire even for 1 µs. The kernel's timers share it; nothing else should use it |
| `init_memory()` | Set up the memory map and turn on the MMU, caches and exception vectors. Called first in `kernel.start` |

Also provided by the platform folder:
- `mkimg1/` (S5L8702): host tool wrapping `kernel.bin` into the image format the boot loader expects.
- `probe/` (S5L8702): device probes, a separate tiny program built instead of the kernel
  (`./build.sh --probe <question>`, see `TOOLCHAIN.md`). It doesn't use the kernel, so it exports
  `kmain`, `kernel_irq`, `kernel_preempt` and `kernel_exception` itself.
- `kernel.ld`: the memory layout. Must define:
  - `__readonly_end`: end of code and constants, 4 KB-aligned;
  - `__stack_bottom` and `__stack_top`: the boot stack, which becomes the thread "main"'s. Place it
    right above the read-only part, so an overflow faults;
  - `__exception_stack_top`, `__irq_stack_top`, `__bss_start`, `__bss_end`.

  Place the `.text.start` section first, and `.text.vectors` at the start of a 4 KB page.

## `arch:cpu`
What is true for any chip with this CPU core. Used by the platform's `hal`, and by the kernel
for CPU-only operations (interrupt masking, context switch).

| Name | Does |
|---|---|
| `_start` (assembly) | Entry point: stacks, `.bss`, then calls `kmain`. Writes nothing outside our image |
| `Translation_Table`, `Page_Table`, `Memory_Type`, `Access` | The MMU's tables (1 MB sections, 4 KB pages) and the attributes a mapping can have |
| `map_sections(...)`, `use_page_table(...)`, `map_pages(...)` | Fill in the tables |
| `map_vectors(table, pages)` | Map the exception vectors at `HIGH_VECTORS` |
| `enable_mmu(table)` | Turn on the MMU and caches with that table (on ARM926 also high vectors and alignment checking) |
| `enable_interrupts()` | Unmask IRQ in the CPU: once, at startup |
| `disable_interrupts() -> u32`, `restore_interrupts(state)` | Mask IRQ around a critical section, then go back to the state before it. Pairs can be nested |
| `wait_for_interrupt()` | Sleep until an interrupt arrives. Used by the idle thread |
| `control_register() -> u32`, `CR_*` | Read the CPU control register, and its bits |
| `switch_context(save_sp, new_sp)` | Save this thread's registers on its stack and its stack pointer in `save_sp^`, then continue the thread whose saved stack pointer is `new_sp` |
| `initial_stack(top, start) -> uintptr` | Prepare a new thread's stack so its first `switch_context` starts `start`; returns the stack pointer to save |
| `spin(count: u32)` | Busy-wait by counting; the duration depends on clock speed and caches |
| `vector_table` (assembly) | Exception vectors; each entry saves an `Exception_Frame` and calls `kernel_exception` |
| `Exception`, `Exception_Frame` | The exception kinds and the registers saved on entry |
| `describe_fault(kind, frame) -> Fault` | A CPU-independent description of a fault (what, pc, address, reason, mode, registers) for the kernel to report |
| `semihost_write(s: string)` | Print through semihosting (emulator / debugger only) |
| `semihost_exit(code: u32) -> !` | Stop through semihosting with an exit code |

All procedures here are `"contextless"`: they must work before Odin's `context` exists and inside
exception handlers.
