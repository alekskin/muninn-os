#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# build.sh: build the OS (or the kernel's tests, or a device probe).
#
# Outputs (in build/; NAME is "kernel", "tests", or "probe-<question>"):
#   NAME.elf   linked image with symbols: for the emulator and GDB
#   NAME.bin   raw bytes of the image, as they'll sit in SDRAM from 0x08000800
#   NAME.lst   full disassembly, handy for learning what the compiler did
#   NAME.map   linker map: which symbol landed where
#   NAME.img1  only for the device: NAME.bin plus the header the DFU loader expects
#
# ./build.sh                     emulator build (debug output via semihosting)
# ./build.sh --device            device build: no semihosting, ends with a reboot
# ./build.sh --tests [--device]  the kernel's tests instead (docs/TOOLCHAIN.md)
# ./build.sh --probe <question>  a device probe instead (docs/TOOLCHAIN.md)
# Extra arguments go to the Odin compiler.
set -euo pipefail
cd "$(dirname "$0")"

# What to build for. The kernel imports "arch:cpu" and "platform:hal"; these
# choose which folders those names mean (the Odin "collections" below).
ARCH=arm926         # the CPU core: arch/$ARCH
PLATFORM=s5l8702    # the chip and board: platform/$PLATFORM

# What to build: the OS (main/), the kernel's tests (tests/), or a probe. The
# first two are small programs on top of kernel/; a probe doesn't use it.
PACKAGE=main
NAME=kernel
DEVICE=0
if [ "${1:-}" = --tests ]; then
    shift
    PACKAGE=tests
    NAME=tests
fi
case "${1:-}" in
--device)
    shift
    DEVICE=1
    set -- -define:SEMIHOSTING=false "$@"
    ;;
--probe)
    PACKAGE="platform/$PLATFORM/probe"
    NAME="probe-$2"
    DEVICE=1
    set -- -define:SEMIHOSTING=false -define:PROBE="$2" "${@:3}"
    ;;
esac

# CPU-specific compiler settings, for Odin and for the assembler.
ODIN_TARGET=(-target:freestanding_arm32 -microarch:arm926ej-s -target-features:"+strict-align")
GCC_TARGET=(-marm -march=armv5te -mfloat-abi=soft)

BUILD=build
mkdir -p "$BUILD"

# 1. Odin -> one ARM object file.
#    -target/-microarch       ARMv5TE code for the ARM926EJ-S core
#    +strict-align            ARMv5 can't do unaligned loads/stores (they return
#                             rotated data, no fault), so the compiler must never
#                             emit them
#    -collection:NAME=DIR     what "NAME:..." in an import refers to
#    -build-mode:obj          give us a .o; we do the linking ourselves
#    -no-entry-point          no OS-style main(); start.S calls kmain
#    -default-to-nil-allocator  no heap yet
#    -no-crt                  no C library: Odin's runtime then supplies memcpy,
#                             memmove and memset itself (the compiler calls them)
#    -debug                   DWARF info so GDB shows Odin source lines
odin build "$PACKAGE" "${ODIN_TARGET[@]}" \
    -collection:arch="arch/$ARCH" -collection:platform="platform/$PLATFORM" \
    -build-mode:obj -no-entry-point -default-to-nil-allocator -no-crt \
    -o:size -debug \
    -out:"$BUILD/${NAME}_odin.o" "$@"

# 2. Assembly: every .S file of the chosen CPU, platform and program becomes
#    build/<name>.o.
ASM_OBJS=()
while IFS= read -r src; do
    obj="$BUILD/$(basename "${src%.S}").o"
    arm-none-eabi-gcc -c "${GCC_TARGET[@]}" -g "$src" -o "$obj"
    ASM_OBJS+=("$obj")
done < <(find "arch/$ARCH" "platform/$PLATFORM" "$PACKAGE" -name '*.S' | sort -u)

# 3. Link, with the platform's memory layout. libgcc supplies the helpers the
#    compiler calls for things the CPU can't do in one instruction (division,
#    soft float).
LIBGCC=$(arm-none-eabi-gcc "${GCC_TARGET[@]}" -print-libgcc-file-name)
arm-none-eabi-ld -T "platform/$PLATFORM/kernel.ld" -Map="$BUILD/$NAME.map" \
    -N --gc-sections -z noexecstack --no-warn-rwx-segments \
    -o "$BUILD/$NAME.elf" "${ASM_OBJS[@]}" "$BUILD/${NAME}_odin.o" "$LIBGCC"

# 4. Raw image and a disassembly listing.
arm-none-eabi-objcopy -O binary "$BUILD/$NAME.elf" "$BUILD/$NAME.bin"
arm-none-eabi-objdump -d -S "$BUILD/$NAME.elf" > "$BUILD/$NAME.lst"

arm-none-eabi-size "$BUILD/$NAME.elf"

# 5. Device image: the image tool runs on this machine, so it's built for the host.
if (( DEVICE )); then
    odin build "platform/$PLATFORM/mkimg1" -out:"$BUILD/mkimg1"
    "$BUILD/mkimg1" "$BUILD/$NAME.bin" "$BUILD/$NAME.img1"
else
    rm -f "$BUILD/$NAME.img1" # never leave an image that doesn't match this build
fi
