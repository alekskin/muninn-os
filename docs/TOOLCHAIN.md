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
  turn them off. `arch/arm926/cpu/stubs.S` defines the names as never-called stubs instead.
- Freestanding Odin has no OS underneath. We provide the entry point, the stack, any allocator,
  and the `context`. Use `proc "c"` for anything called from assembly or interrupts.
- **No inline assembly on our target** [verified 2026-12-04, `dev-2026-10`]: Odin's `asm`
  templates work only on amd64, arm64 and riscv64. `freestanding_arm32` fails with "asm templates
  are currently only supported on ..."; the older string-based `asm` syntax is gone. So every
  instruction Odin can't express goes in a `.S` file, as a small procedure Odin calls.
- Assembly (`.S`, assembled with `arm-none-eabi-gcc -c`) only for: exception vectors, IRQ/abort
  entry stubs, the context switch, CP15 (MMU/cache) maintenance, the clock switch that must
  run from IRAM, and tests that need exact register contents. The build assembles every `.S` of
  the CPU, platform and program folders.
- Debugging: the system `gdb` supports ARM (`gdb build/kernel.elf -ex 'target remote :1234'`).
- The real build is `./build.sh` (outputs in `build/`); it documents every flag. Extra arguments
  go to the Odin compiler. `./build.sh --device` builds without semihosting and also writes
  `build/kernel.img1`, the image to send to the device.
- `./run.sh` builds and runs in the emulator; debug output comes through ARM semihosting
  (`swi 0x123456`). It needs `MUNINN_EMU` (the emulator binary), set in the environment or in
  a git-ignored `local.env`. `./run.sh --gdb` starts halted with a GDB server on :1234.
  `./run.sh --device` runs the device build with semihosting off and stops at the chip reset.
  Further arguments go to `build.sh`, e.g. `./run.sh --tests -define:FAULT_TEST=trap` ends
  the run with a deliberate fault (`trap`, `prefetch`, `alignment`, `bounds`, `null_call`, `odd_call`, `null_read`,
  `write_code`, `stack_overflow`, `assert`, `panic`) to check fault reports.
- **Tests:** `./test.sh` runs everything below in the emulator and checks the results; it exits with
  1 if anything fails. Run it before every commit.
  - The kernel's own tests, a separate program (`tests/`, built with `./build.sh --tests`, run alone
    with `./run.sh --tests`). Each one asserts its result, so a
    failure ends the run with exit code 1; a full pass ends with `all tests passed`.
    - Clock: the 64-bit clock never goes backwards and keeps pace with the hardware counter.
    - Alarm: 1 ms alarms for one second of clock time. `-define:ALARM_TEST_SECONDS=<n>` makes it
      longer, e.g. 10 for a device run (`./build.sh --tests --device` writes `build/tests.img1`) that
      should reboot after about 10 seconds.
    - Interrupt masking: a masked section inside another one must not unmask interrupts early.
    - Alarm replacement: an alarm that ran out while interrupts were masked is replaced by a 20 ms
      one; only the new one may fire.
    - Time slices: two busy threads of equal priority share the CPU for 500 ms. They must take
      turns every slice and get the same time: also while a more important thread keeps
      interrupting them, and when the second one joins later.
    - Priorities: threads created in mixed order must run by priority, and in line within a level;
      a preempted thread keeps its place at the front of its level.
    - Timers: timers started in mixed order fire by deadline; a stopped timer never fires.
    - Timeout: a wait nobody ends times out on time, and the thread leaves the queue.
    - Timeouts in a queue: of five waiting threads, three time out (from the middle, the end and
      the start of the queue) and two are woken; a woken thread's timeout never fires.
    - Semaphore count: units are acquired until none is left, then an acquire times out; a unit
      released while nobody waits is kept.
    - Semaphore order: four threads wait; each release wakes the most important (equal ones in
      order of arrival), and it runs before the releasing thread goes on.
    - Semaphore signals: an interrupt releases 2000 units at uneven moments; a thread acquires
      every one, exactly once.
    - Blocking: a blocked thread gets no turns, and none of 5000 wake-ups from interrupts, at uneven
      moments, gets lost.
    - Preemption: an interrupt wakes a more important thread 2000 times while main never yields;
      it must run at once (within 50 µs), and main's registers and flags must survive every time.
    - Wait for interrupt: the CPU sleeps until a 20 ms timer and wakes up exactly once.
    - Sleep: main sleeps 20 ms (the idle thread runs meanwhile) and wakes on time.
    - Idle: main ends, so only the idle thread is left; a timer must still fire.
  - Every `FAULT_TEST`, one run each, checking that the right report appears.
  - The OS itself (`main/`), also as the device build (which has no output: only that it ends with a chip reset), and that all device
    probes build.
- **Device probes:** `./build.sh --probe <question>` builds `build/probe-<question>.img1`, a
  separate tiny program instead of the kernel (`platform/s5l8702/probe/`). It answers one yes/no
  question about the state the device starts our code in, then reboots: **after a
  delay** for yes, **at once** for no. Questions: `baseline` (never delays: the reboot time alone), `calibrate` (always delays: time it to learn the
  CPU speed), `cached` (the same delay with our MMU and caches on), `fault` (with our MMU on, does a null read reach our exception handler?), `mmu` (is the MMU on?), `caches` (is a cache on?), `address0` (is address 0
  writable RAM, the same as IRAM0? Writes memory: only run it when the MMU is off).
  The delay is ~15 s on the device after DFU; `-define:PROBE_DELAY=<count>` changes it.
  `./run.sh --probe <question>` runs one in the emulator (which answers like an MMU-less chip
  with IRAM at address 0, unlike the device).

## Images
- **Emulator:** an ELF with its own load addresses and entry point.
- **Device (tethered DFU):** code linked for `0x08000800`, prefixed by a 0x800-byte IMG1 header,
  written by `platform/s5l8702/mkimg1`:

  | Offset | Size | Field | Our value |
  |---|---|---|---|
  | 0x00 | 4 | magic (the chip) | `'8702'` |
  | 0x04 | 3 | version | `'1.0'` |
  | 0x07 | 1 | format | `2` (signed, not encrypted) |
  | 0x08 | 4 | entry offset | 0 |
  | 0x0C | 4 | body length, padded to 16 | |
  | 0x10 | 4 | data length (body + signature + certificates) | = body length |
  | 0x14 | 4 | certificate offset (from body start) | = body length |
  | 0x18 | 4 | certificate length | 0 |

  Everything else up to 0x800 is zero; the body follows. [device: an image with exactly this
  header was accepted and ran, 2026-12-11]. Which fields the loader actually checks is unknown.
