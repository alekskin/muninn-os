#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# build.sh: build the kernel image.
#
# Outputs (in build/):
#   kernel.elf   linked image with symbols: for the emulator and GDB
#   kernel.bin   raw bytes of the image, as they'll sit in SDRAM from 0x08000800
#   kernel.lst   full disassembly, handy for learning what the compiler did
#   kernel.map   linker map: which symbol landed where
#
# Extra arguments go to the Odin compiler, e.g. a build without semihosting:
#   ./build.sh -define:SEMIHOSTING=false
set -euo pipefail
cd "$(dirname "$0")"

BUILD=build
mkdir -p "$BUILD"

# 1. Odin -> one ARM object file.
#    -target/-microarch       ARMv5TE code for the ARM926EJ-S core
#    +strict-align            ARMv5 can't do unaligned loads/stores (they return
#                             rotated data, no fault), so the compiler must never
#                             emit them
#    -build-mode:obj          give us a .o; we do the linking ourselves
#    -no-entry-point          no OS-style main(); start.S calls kmain
#    -default-to-nil-allocator  no heap yet
#    -no-crt                  no C library: Odin's runtime then supplies memcpy,
#                             memmove and memset itself (the compiler calls them)
#    -debug                   DWARF info so GDB shows Odin source lines
odin build kernel \
    -target:freestanding_arm32 -microarch:arm926ej-s \
    -target-features:"+strict-align" \
    -build-mode:obj -no-entry-point -default-to-nil-allocator -no-crt \
    -o:size -debug \
    -out:"$BUILD/kernel_odin.o" "$@"

# 2. Assembly: every kernel/*.S becomes build/<name>.o.
ASM_OBJS=()
for src in kernel/*.S; do
    obj="$BUILD/$(basename "${src%.S}").o"
    arm-none-eabi-gcc -c -marm -march=armv5te -g "$src" -o "$obj"
    ASM_OBJS+=("$obj")
done

# 3. Link. libgcc supplies the helpers the compiler calls for things the CPU
#    can't do in one instruction (division, soft float).
LIBGCC=$(arm-none-eabi-gcc -marm -march=armv5te -mfloat-abi=soft -print-libgcc-file-name)
arm-none-eabi-ld -T link/kernel.ld -Map="$BUILD/kernel.map" \
    -N --gc-sections -z noexecstack --no-warn-rwx-segments \
    -o "$BUILD/kernel.elf" "${ASM_OBJS[@]}" "$BUILD/kernel_odin.o" "$LIBGCC"

# 4. Raw image and a disassembly listing.
arm-none-eabi-objcopy -O binary "$BUILD/kernel.elf" "$BUILD/kernel.bin"
arm-none-eabi-objdump -d -S "$BUILD/kernel.elf" > "$BUILD/kernel.lst"

arm-none-eabi-size "$BUILD/kernel.elf"
