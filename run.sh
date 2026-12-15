#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# run.sh: build the kernel and run it in the emulator, showing its debug output.
#
#   ./run.sh          run until the kernel exits (or the timeout hits);
#                     exits with the kernel's exit code
#   ./run.sh --device run the device build as the device would: no semihosting,
#                     so no output; the emulator stops when the kernel resets the chip
#   ./run.sh --tests [--device]
#                     run the kernel's tests instead (test.sh runs all of them)
#   ./run.sh --probe <question>
#                     run a device probe (see build.sh) the same way
#   ./run.sh --gdb    start halted, with a GDB server on port 1234; no timeout.
#                     Then, in another terminal:
#                       gdb build/kernel.elf -ex 'target remote :1234'
# Further arguments go to build.sh, e.g. ./run.sh --tests -define:FAULT_TEST=trap
#
# The emulator (QEMU with an iPod-Classic machine) isn't part of this repository.
# Point MUNINN_EMU at its binary, in the environment or in a git-ignored
# ./local.env file containing a line like:
#   MUNINN_EMU=/path/to/qemu-system-arm
set -euo pipefail
cd "$(dirname "$0")"

if [ -f local.env ]; then
    source local.env
fi
EMU=${MUNINN_EMU:-qemu-system-arm}
TIMEOUT=${MUNINN_TIMEOUT:-10} # seconds; a hung kernel must not hang the terminal
MAX_OUTPUT=1M                 # cap the output: a print loop must not fill the disk

SEMIHOSTING=on
ELF=build/kernel.elf
BUILD_ARGS=()
EXTRA=()
if [ "${1:-}" = --tests ]; then
    shift
    BUILD_ARGS=(--tests)
    ELF=build/tests.elf
fi
case "${1:-}" in
--device)
    shift
    BUILD_ARGS+=(--device)
    SEMIHOSTING=off
    EXTRA=(-no-reboot) # a chip reset ends the run instead of booting again
    ;;
--probe)
    BUILD_ARGS=(--probe "$2")
    shift 2
    ELF="build/probe-${BUILD_ARGS[1]}.elf"
    SEMIHOSTING=off
    EXTRA=(-no-reboot)
    ;;
--gdb)
    shift
    EXTRA=(-s -S) # -s: GDB server on :1234, -S: CPU halted at the first instruction
    TIMEOUT=0     # 0 = no time limit
    ;;
esac
./build.sh "${BUILD_ARGS[@]}" "$@" > /dev/null

# Semihosting output arrives on the emulator's stderr; its stdout has nothing
# for us. So: stderr into the pipe, stdout discarded, and the emulator's own
# "loaded ELF" note filtered out.
#
# -icount shift=2: the emulated clock advances 2^2 = 4 ns per instruction, close
# to the real CPU's 216 MHz, however busy this machine is. With shift=auto it
# jumps to keep up with real time, and alarms come late or not at all.
set +e
timeout "$TIMEOUT" "$EMU" -M iPod-Classic,semihosting=$SEMIHOSTING \
    -kernel "$ELF" -icount shift=2 \
    -serial null -display none -monitor none "${EXTRA[@]}" \
    2>&1 >/dev/null | grep -v --line-buffered 'info: loaded ELF' | head -c "$MAX_OUTPUT"
status=${PIPESTATUS[0]}
set -e

if [ "$status" -eq 124 ]; then
    echo "[timed out after ${TIMEOUT}s]"
else
    echo "[exit code $status]"
fi
exit "$status"
