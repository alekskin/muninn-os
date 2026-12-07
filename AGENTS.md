# AGENTS.md: guidance for agents working in this repo

## What this project is

A from-scratch OS for the iPod classic 6th gen (S5L8702), written in Odin.
A learning project: favour code the user can read and understand over clever shortcuts.
Explain design choices.

## Read first, always

- `internal-docs/NOTES.md`: findings log, dead ends, current next steps.
- `internal-docs/EPIC.md`: the plan; work from its tasks and keep their status current.
- `docs/HARDWARE.md` before touching any register.
- `internal-docs/README.md`, if present: local-only working material (see below).

## Public repo vs `internal-docs/`

- **This repository is public.** Tracked files must not reference other projects,
other people's work, or our own earlier projects: no names, paths, links or "based on" notes.
Hardware facts are written as facts.

- **`internal-docs/` is git-ignored and local-only.** It holds reference material,
tools (the emulator, the device-boot tool), notes about the original firmware, and earlier projects.
Use it freely for work, but never copy its references into tracked files and never commit it.

- Before every commit, check that no tracked file mentions anything from `internal-docs/` except the folder itself.

## Ground rules

- **We write everything ourselves.** No code copied from other projects or from decompiled firmware.
Implement hardware facts (addresses, register meanings, init sequences) in our own code.

- Language: **Odin**. Assembly only where it's unavoidable: exception vectors, IRQ entry, context switch, cache/MMU maintenance.

- Every milestone must be demonstrable, in the emulator first, then on the device.

## Code structure

- **Keep common code separate from platform-specific code.** Platform-specific details live
  behind small interfaces: the CPU architecture (modes, exception entry, caches/MMU), the chip
  (register addresses, timers, clocks, reset), the board (what is wired where), and
  emulator-only facilities (semihosting).
- Common code (kernel core, logging, UI, ...) only calls those interfaces. It never touches
  registers, CPU instructions or platform constants directly.
- A new chip or target should mean writing a new implementation of the interfaces, not
  editing common code.
- **Don't over-abstract.** Some duplication is better than a bad abstraction. Add an interface
  or a layer only for a difference that exists (or is certain soon), not for one that might
  appear one day. Keep interfaces small and concrete; it's easier to extract an abstraction
  later from two real implementations than to fix a wrong one guessed from a single one.

## Documentation rules (do this as you go)

1. Log findings in `internal-docs/NOTES.md` immediately: new facts, decisions, dead ends. Chat is invisible to the next agent.
2. Record negative results too ("X does not work because Y").
3. Keep "Next steps" at the bottom of `internal-docs/NOTES.md` current.
4. When a hardware fact is verified, update `docs/HARDWARE.md` and say how it was verified.

## Environment gotchas

- **`/tmp` is a RAM tmpfs** on the dev machine (3.9 GB of 7.7 GB RAM): never keep important files there,
clean up temporary files, and cap every emulator log (`head -c 10M`, or stderr to `/dev/null`).
A runaway log once forced a hard reset.

- Emulator usage and its gotchas: `internal-docs/TOOLING.md`.

- Never `pkill` emulators by name: other agents may be running theirs. Kill your own PID.

## Safety (the real device)

- Running our code on the iPod is **RAM-only (tethered DFU boot)** and reversible.
Even so, get the user's explicit go-ahead before every device run, and say exactly what will run.

- **Never write the iPod's NOR flash or disk** without explaining the exact step and getting explicit approval.
NOR holds the bootloader and per-device data (serials, keys): back it up first.

- A hung device can take a full battery drain to recover (it happened once).
Prefer images that reboot themselves on failure.

## Working with git

- Do not add yourself as commit author and don't reference yourself in commit message or description
- Never reference task numbers (e.g. `M0-1`) in commit messages: the plan is private, so the
  numbers mean nothing in the public history.
- Keep commit messages short and concise: a summary line, plus at most a few lines of body when
  really needed.
