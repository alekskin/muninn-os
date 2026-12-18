// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "base:runtime"

import "arch:cpu"
import "platform:hal"

// Called from the CPU's exception entry. For now every exception is fatal.
@(export)
kernel_exception :: proc "c" (kind: cpu.Exception, frame: ^cpu.Exception_Frame) -> ! {
    f := cpu.describe_fault(kind, frame)

    println()
    print("*** FAULT: ")
    print(f.what)
    println(" ***")
    print("pc:      ")
    println_hex(f.pc)
    if address, ok := f.address.?; ok {
        print("address: ")
        print_hex(u32(address))
        print(" (")
        print(f.reason)
        println(")")
    }
    print("mode:    ")
    println(f.mode)

    for r, i in f.registers {
        print(r.name)
        for _ in len(r.name) ..< 5 {
            print(" ")
        }
        print_hex(r.value)
        print("\n" if i % 4 == 3 || i == len(f.registers) - 1 else "  ")
    }

    hal.halt(1)
}

// Installed as context.assertion_failure_proc in kernel_context: assert and panic end here.
assertion_failure :: proc(prefix, message: string, loc: runtime.Source_Code_Location) -> ! {
    println()
    print("*** ")
    print(prefix)
    if message != "" {
        print(": ")
        print(message)
    }
    println(" ***")

    // Only the file name: the full path is the build machine's.
    file := loc.file_path
    for i := len(file) - 1; i >= 0; i -= 1 {
        if file[i] == '/' {
            file = file[i + 1:]
            break
        }
    }
    print("at ")
    print(file)
    print("(")
    print_uint(u32(loc.line))
    print(":")
    print_uint(u32(loc.column))
    print("), in ")
    println(loc.procedure)

    hal.halt(1)
}
