// SPDX-License-Identifier: GPL-3.0-or-later
package cpu

// Values = vector table offset / 4; must match the EXC_* numbers in vectors.S.
Exception :: enum u32 {
    Reset                 = 0,
    Undefined_Instruction = 1,
    Swi                   = 2,
    Prefetch_Abort        = 3,
    Data_Abort            = 4,
    Reserved              = 5,
    Irq                   = 6,
    Fiq                   = 7,
}

// Filled in by vectors.S; the layout must match its FRAME_* offsets.
Exception_Frame :: struct {
    r:             [13]u32,
    sp, lr:        u32, // of the interrupted mode
    pc:            u32, // the instruction that caused the exception
    psr:           u32, // the interrupted code's status register
    fault_address: u32, // CP15 FAR
    fault_status:  u32, // CP15 FSR
    _:             u32,
}
// vectors.S writes this frame at fixed offsets; fail the build if the struct drifts from them.
#assert(offset_of(Exception_Frame, pc) == 15 * 4)
#assert(offset_of(Exception_Frame, fault_status) == 18 * 4)
#assert(size_of(Exception_Frame) == 20 * 4)

Fault_Register :: struct {
    name:  string,
    value: u32,
}

// A CPU-independent description of a fatal exception, for the kernel to report.
Fault :: struct {
    what:      string,
    pc:        uintptr,
    address:   Maybe(uintptr), // the data address accessed, if known
    reason:    string, // why the access failed, if known
    mode:      string, // the CPU mode that was interrupted
    registers: [17]Fault_Register,
}

describe_fault :: proc "contextless" (kind: Exception, frame: ^Exception_Frame) -> (f: Fault) {
    f.what = EXCEPTION_NAMES[kind]
    // pc isn't always a multiple of 4: a call to a bad, odd address runs Thumb
    // code. Reading there would fault again and hide the real fault.
    if kind == .Undefined_Instruction && frame.pc % 4 == 0 && (^u32)(uintptr(frame.pc))^ == TRAP_INSTRUCTION {
        f.what = "trap (Odin runtime check, panic or intrinsics.trap)"
    }
    f.pc = uintptr(frame.pc)
    f.mode = mode_name(frame.psr)
    if kind == .Data_Abort {
        f.address = uintptr(frame.fault_address)
        f.reason = fault_reason(frame.fault_status)
    }
    for i in 0 ..< 13 {
        f.registers[i] = {REGISTER_NAMES[i], frame.r[i]}
    }
    f.registers[13] = {"sp", frame.sp}
    f.registers[14] = {"lr", frame.lr}
    f.registers[15] = {"pc", frame.pc}
    f.registers[16] = {"cpsr", frame.psr}
    return
}

// The undefined instruction Odin's runtime and intrinsics.trap() stop the program with.
@(private) TRAP_INSTRUCTION :: 0xe7ffdefe

@(private)
EXCEPTION_NAMES := [Exception]string {
    .Reset                 = "jump to the reset vector",
    .Undefined_Instruction = "undefined instruction",
    .Swi                   = "unexpected SWI",
    .Prefetch_Abort        = "prefetch abort",
    .Data_Abort            = "data abort",
    .Reserved              = "reserved exception",
    .Irq                   = "unexpected IRQ",
    .Fiq                   = "unexpected FIQ",
}

@(private)
REGISTER_NAMES := [13]string{"r0", "r1", "r2", "r3", "r4", "r5", "r6", "r7", "r8", "r9", "r10", "r11", "r12"}

// CPU modes: the low 5 bits of a status register (same values as psr.h).
@(private) MODE_MASK :: 0x1F
@(private) MODE_USR  :: 0x10
@(private) MODE_FIQ  :: 0x11
@(private) MODE_IRQ  :: 0x12
@(private) MODE_SVC  :: 0x13
@(private) MODE_ABT  :: 0x17
@(private) MODE_UND  :: 0x1B
@(private) MODE_SYS  :: 0x1F

@(private)
mode_name :: proc "contextless" (psr: u32) -> string {
    switch psr & MODE_MASK {
    case MODE_USR: return "user"
    case MODE_FIQ: return "FIQ"
    case MODE_IRQ: return "IRQ"
    case MODE_SVC: return "supervisor"
    case MODE_ABT: return "abort"
    case MODE_UND: return "undefined"
    case MODE_SYS: return "system"
    }
    return "invalid"
}

// Fault causes: the low 4 bits of the FSR (ARMv5 ARM ARM, "Fault Status Register").
// Each cause has two codes: one for section-mapped memory, one for page-mapped.
@(private) FSR_STATUS_MASK         :: 0xF
@(private) FSR_ALIGNMENT           :: 0b0001
@(private) FSR_ALIGNMENT_2         :: 0b0011
@(private) FSR_TRANSLATION_SECTION :: 0b0101
@(private) FSR_TRANSLATION_PAGE    :: 0b0111
@(private) FSR_DOMAIN_SECTION      :: 0b1001
@(private) FSR_DOMAIN_PAGE         :: 0b1011
@(private) FSR_PERMISSION_SECTION  :: 0b1101
@(private) FSR_PERMISSION_PAGE     :: 0b1111

@(private)
fault_reason :: proc "contextless" (fsr: u32) -> string {
    switch fsr & FSR_STATUS_MASK {
    case FSR_ALIGNMENT, FSR_ALIGNMENT_2:
        return "alignment"
    case FSR_TRANSLATION_SECTION, FSR_TRANSLATION_PAGE:
        return "translation: address not mapped"
    case FSR_DOMAIN_SECTION, FSR_DOMAIN_PAGE:
        return "domain: access not allowed"
    case FSR_PERMISSION_SECTION, FSR_PERMISSION_PAGE:
        return "permission: access not allowed"
    }
    return "external abort or other"
}
