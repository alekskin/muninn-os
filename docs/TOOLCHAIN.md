# Toolchain

## Odin cross-compilation [verified 2026-12-01]
- Compiler: system `odin` (`dev-2026-10`). Target flags that produce correct code for the SoC:
  ```
  odin build <pkg> -target:freestanding_arm32 -microarch:arm926ej-s -target-features:"+strict-align" \
      -build-mode:obj -no-entry-point -default-to-nil-allocator -no-crt -o:size
  ```
  The output object has `Tag_CPU_arch: v5TE`, ARM + Thumb-1 (`arm-none-eabi-readelf -A`).
- Link with the GNU ARM tools (`arm-none-eabi-{gcc,ld,objcopy,objdump,readelf}`, gcc 16.2) and
  our own linker script.
- **The CPU has no divide instruction**, so the compiler emits calls to `__udivsi3`,
  `__aeabi_*` and similar. Either link `libgcc.a` (`arm-none-eabi-gcc -print-libgcc-file-name`
  with the matching multilib) or write our own. A float→half helper call also appeared in the
  test object (from Odin's runtime). Division by a *constant* needs no helper: the compiler
  multiplies by a reciprocal instead (`/ 10` → `umull` with `0xcccccccd`).
- **`-no-crt`**: without a C library nothing provides `memcpy`/`memmove`/`memset`, which the
  compiler calls (e.g. for `copy`). With `-no-crt`, Odin's runtime defines them itself.
- **Unwind tables pull in libgcc's unwinder.** Odin emits ARM unwind tables that name
  `__aeabi_unwind_cpp_pr0`. The linker resolves that from libgcc (dragging in `abort`, `memcpy`,
  `__exidx_start`) *before* the linker script discards the tables, and Odin has no flag to
  turn them off. `kernel/stubs.S` defines the names as never-called stubs instead.
- Freestanding Odin has no OS underneath. We provide the entry point, the stack, any allocator,
  and the `context`. Use `proc "c"` for anything called from assembly or interrupts.
- **No inline assembly on our target** [verified 2026-12-04, `dev-2026-10`]: Odin's `asm`
  templates work only on amd64, arm64 and riscv64. `freestanding_arm32` fails with "asm templates
  are currently only supported on ..."; the older string-based `asm` syntax is gone. So every
  instruction Odin can't express goes in a `.S` file, as a small procedure Odin calls.
- Assembly (`.S`, assembled with `arm-none-eabi-gcc -c`) only for: exception vectors, IRQ/abort
  entry stubs, the context switch, CP15 (MMU/cache) maintenance, and the clock switch that must
  run from IRAM.
- Debugging: the system `gdb` supports ARM (`gdb build/kernel.elf -ex 'target remote :1234'`).
- The real build is `./build.sh` (outputs in `build/`); it documents every flag. Extra arguments
  go to the Odin compiler, e.g. `./build.sh -define:SEMIHOSTING=false`.
- `./run.sh` builds and runs in the emulator; debug output comes through ARM semihosting
  (`swi 0x123456`). It needs `MUNINN_EMU` (the emulator binary), set in the environment or in
  a git-ignored `local.env`. `./run.sh --gdb` starts halted with a GDB server on :1234.

## Images
- **Emulator:** an ELF with its own load addresses and entry point.
- **Device (tethered DFU):** code linked for `0x08000800`, prefixed by a 0x800-byte IMG1 header:
  magic `'8702'`, byte 7 = `2` (unencrypted), payload length in the three words at `+0x0C`,
  `+0x10`, `+0x14`. Which other header fields the loader checks is still unknown. A tool for this
  is task M0-3.
