# Toolchain

## Odin cross-compilation [verified 2026-12-01]
- Compiler: system `odin` (`dev-2026-10`). Target flags that produce correct code for the SoC:
  ```
  odin build <pkg> -target:freestanding_arm32 -microarch:arm926ej-s -target-features:"+strict-align" \
      -build-mode:obj -no-entry-point -default-to-nil-allocator -o:size
  ```
  The output object has `Tag_CPU_arch: v5TE`, ARM + Thumb-1 (`arm-none-eabi-readelf -A`).
- Link with the GNU ARM tools (`arm-none-eabi-{gcc,ld,objcopy,objdump,readelf}`, gcc 16.2) and
  our own linker script.
- **The CPU has no divide instruction**, so the compiler emits calls to `__udivsi3`,
  `__aeabi_*` and similar. Either link `libgcc.a` (`arm-none-eabi-gcc -print-libgcc-file-name`
  with the matching multilib) or write our own. A float→half helper call also appeared in the
  test object (from Odin's runtime).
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
- The real build is `./build.sh` (outputs in `build/`); it documents every flag.

## Images
- **Emulator:** an ELF with its own load addresses and entry point.
- **Device (tethered DFU):** code linked for `0x08000800`, prefixed by a 0x800-byte IMG1 header:
  magic `'8702'`, byte 7 = `2` (unencrypted), payload length in the three words at `+0x0C`,
  `+0x10`, `+0x14`. Which other header fields the loader checks is still unknown. A tool for this
  is task M0-3.
