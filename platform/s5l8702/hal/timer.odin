// SPDX-License-Identifier: GPL-3.0-or-later
package hal

// Two of the chip's eight timers, both 32-bit and counting at 1 MHz:
//   timer E  the clock: free-running, its count is the time in microseconds
//   timer F  the alarm: one interrupt after a given number of microseconds

@(private) TIMER_E :: 0x3C70_00A0
@(private) TIMER_F :: 0x3C70_00C0

// Registers, relative to a timer's base.
@(private) TIMER_CON   :: 0x00 // configuration
@(private) TIMER_CMD   :: 0x04 // start, stop, clear
@(private) TIMER_DATA0 :: 0x08 // the count at which INT0 fires, and the counter restarts
@(private) TIMER_PRE   :: 0x10 // prescaler: the source clock is divided by PRE + 1
@(private) TIMER_CNT   :: 0x14 // the current count

@(private) CON_INT0_ENABLE :: 1 << 12 // interrupt when the count reaches DATA0
@(private) CON_SOURCE_DIV1 :: 4 << 8  // source clock ÷ 1 (timers E-H only)
@(private) CON_ECLK        :: 1 << 6  // source clock: the 12 MHz crystal
@(private) CMD_START       :: 1 << 0
@(private) CMD_CLEAR       :: 1 << 1  // reset the counter to 0 and load DATA0
@(private) PRE_1MHZ        :: 11      // 12 MHz ÷ (11 + 1) = 1 MHz

// Interrupt status of the 32-bit timers, 3 bits each; write 1s to clear.
@(private) TSTAT   :: 0x3C70_0118
@(private) TSTAT_F :: 0b111 << 16

@(private) INTERRUPT_TIMER32 :: 7 // shared by timers E-H

// Clock gate of the timer block: 1 = clock off.
@(private) PWRCON1       :: 0x3C50_004C
@(private) PWRCON1_TIMER :: 1 << 5

init_timers :: proc "contextless" () {
    write32(PWRCON1, read32(PWRCON1) &~ PWRCON1_TIMER)

    write32(TIMER_E + TIMER_CMD, 0)
    write32(TIMER_E + TIMER_CON, CON_SOURCE_DIV1 | CON_ECLK)
    write32(TIMER_E + TIMER_PRE, PRE_1MHZ)
    write32(TIMER_E + TIMER_DATA0, 0xFFFF_FFFF) // count the full 32 bits
    write32(TIMER_E + TIMER_CMD, CMD_CLEAR | CMD_START)

    write32(TIMER_F + TIMER_CMD, 0)
    write32(TIMER_F + TIMER_CON, CON_INT0_ENABLE | CON_SOURCE_DIV1 | CON_ECLK)
    write32(TIMER_F + TIMER_PRE, PRE_1MHZ)
    enable_interrupt(INTERRUPT_TIMER32, timer32_interrupt)
}

// Microseconds since init_timers. Wraps after about 71 minutes.
clock_us :: proc "contextless" () -> u32 {
    return read32(TIMER_E + TIMER_CNT)
}

// Call handler once, delay_us microseconds from now (at least 1), from the
// IRQ. Replaces an alarm that hasn't fired yet.
set_alarm :: proc "contextless" (delay_us: u32, handler: Interrupt_Handler) {
    write32(TIMER_F + TIMER_CMD, 0)
    write32(TSTAT, TSTAT_F) // the old alarm may have just run out: forget it
    alarm_handler = handler
    write32(TIMER_F + TIMER_DATA0, delay_us)
    write32(TIMER_F + TIMER_CMD, CMD_CLEAR | CMD_START)
}

@(private) alarm_handler: Interrupt_Handler

@(private)
timer32_interrupt :: proc "contextless" () {
    if read32(TSTAT) & TSTAT_F != 0 {
        write32(TIMER_F + TIMER_CMD, 0) // one alarm only: stop before it repeats
        write32(TSTAT, TSTAT_F)         // then acknowledge: the timer drops the line
        alarm_handler()
    }
}
