// SPDX-License-Identifier: GPL-3.0-or-later
// mkimg1: wraps a raw kernel image in the IMG1 header the S5L8702 DFU loader expects.
// Runs on the host, not on the iPod.
package mkimg1

import "core:fmt"
import "core:os"

HEADER_SIZE :: 0x800 // the body starts here; the loader jumps to load address + 0x800

Img1_Header :: struct #packed {
    magic:            [4]u8, // the chip: "8702"
    version:          [3]u8, // "1.0"
    format:           u8, // 2 = signed, not encrypted
    entry_offset:     u32le,
    body_length:      u32le,
    data_length:      u32le, // body + signature + certificates
    cert_offset:      u32le, // from the start of the body
    cert_length:      u32le,
}
// The loader reads these bytes at fixed offsets: fail the build if the layout ever changes.
#assert(size_of(Img1_Header) == 0x1C)

FORMAT_SIGNED :: 2

main :: proc() {
    if len(os.args) != 3 {
        fmt.eprintln("usage: mkimg1 <kernel.bin> <out.img1>")
        os.exit(2)
    }
    body, err := os.read_entire_file(os.args[1], context.allocator)
    if err != nil {
        fmt.eprintln("mkimg1: cannot read", os.args[1], err)
        os.exit(1)
    }

    // The loader works in 16-byte (AES block) units, so the body is padded to that.
    body_len := (len(body) + 15) &~ 15

    out := make([]u8, HEADER_SIZE + body_len) // zero-filled: padding and unused fields stay 0
    header := (^Img1_Header)(&out[0])
    header^ = {
        magic        = {'8', '7', '0', '2'},
        version      = {'1', '.', '0'},
        format       = FORMAT_SIGNED,
        entry_offset = 0,
        body_length  = u32le(body_len),
        data_length  = u32le(body_len), // no signature, no certificates
        cert_offset  = u32le(body_len),
        cert_length  = 0,
    }
    copy(out[HEADER_SIZE:], body)

    if werr := os.write_entire_file(os.args[2], out); werr != nil {
        fmt.eprintln("mkimg1: cannot write", os.args[2], werr)
        os.exit(1)
    }
    fmt.printfln("%s: %d bytes (body %d)", os.args[2], len(out), body_len)
}
