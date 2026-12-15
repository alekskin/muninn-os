# MuninnOS

A from-scratch operating system for the **iPod classic 6th generation** (MB150, Samsung
S5L8702 SoC), written in **Odin**.

**The name:** in Norse mythology, the god Odin has two ravens, Huginn ("thought") and Muninn
("memory"), who fly over the world and bring back what they've seen.

It's mostly a learning project: every layer, from the boot code and kernel to the drivers,
the UI and the library, is written by us and understood by us.

## Goals
- Replace the original firmware completely: users never need it.
- Look and feel like the original iPod software, but better.
- Built-in **Bluetooth** (an ESP32 module inside the case): audio, headphone controls,
  pairing UI, status-bar icon.
- Battery life at least as good as the original firmware.
- Sync with iTunes/Finder (leaning towards full compatibility, decided later), plus a
  companion desktop app focused on the iPod experience.

## How we build it
Bottom-up, one module at a time, and every step must produce something we can see running.
Boot → visible output → timer and interrupts → **kernel** → input and power → display →
storage → audio → USB.

## Repository layout
| Path | What |
|---|---|
| `docs/HARDWARE.md` | What we know about the hardware: memory map, peripherals, boot chain |
| `docs/TOOLCHAIN.md` | Odin cross-compilation and image formats |
| `docs/KERNEL.md` | Kernel design: scheduling, time, interrupts, memory |
| `AGENTS.md` | Working rules for AI agents in this repo |
| `build.sh` | Builds the kernel into `build/` (ELF, raw binary, disassembly, linker map) |
| `run.sh` | Builds and runs the kernel in the emulator, showing its debug output |
| `test.sh` | Runs all automatic tests in the emulator |
| `main/` | MuninnOS itself: the program that runs on the device |
| `kernel/` | Common kernel code, a library; uses only the interfaces below |
| `tests/` | The kernel's tests, a program of their own |
| `arch/arm926/` | CPU-specific code (ARM926EJ-S): boot entry, exception vectors, semihosting |
| `platform/s5l8702/` | Chip-specific code (S5L8702): the `hal` interface, memory layout |
| `docs/PORTING.md` | The interfaces a CPU or platform implementation must provide |
| `LICENSE` | GPL-3.0 licence text |

## Licence
Copyright (C) 2026 Aleksandr Babkin

MuninnOS is free software: you can redistribute it and/or modify it under the terms of the
GNU General Public License as published by the Free Software Foundation, either version 3 of
the License, or (at your option) any later version. It is distributed in the hope that it
will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See [`LICENSE`](LICENSE) for the full
text.

Source files carry the tag `SPDX-License-Identifier: GPL-3.0-or-later`.
