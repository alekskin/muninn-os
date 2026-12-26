// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "base:runtime"

import "arch:cpu"
import "platform:hal"

// Calls callback once, from the timer interrupt, when its time comes. The
// record belongs to the caller and must outlive the wait: a global, never a
// local. All timers share the hardware alarm, set for the earliest of them.
Timer :: struct {
    deadline: u64, // when, on the now_us clock
    callback: Timer_Callback,
    next:     ^Timer, // the timer after this one in the list
    pending:  bool,
}

// Runs inside the timer interrupt: it must be short and never wait.
Timer_Callback :: #type proc "contextless" (t: ^Timer)

// Calls callback delay_us microseconds from now, or a little later. A timer
// that is already pending starts over.
timer_start :: proc "contextless" (t: ^Timer, delay_us: u64, callback: Timer_Callback) {
    state := cpu.disable_interrupts()
    defer cpu.restore_interrupts(state)
    if t.pending do remove_timer(t)
    t.deadline = now_us() + delay_us
    t.callback = callback
    insert_timer(t)
    plan_alarm()
}

// Takes the timer out before it fires; false if it wasn't pending.
timer_stop :: proc "contextless" (t: ^Timer) -> bool {
    state := cpu.disable_interrupts()
    defer cpu.restore_interrupts(state)
    if !t.pending do return false
    remove_timer(t)
    plan_alarm()
    return true
}

// The current thread waits delay_us microseconds, or a little longer, using no CPU.
sleep :: proc(delay_us: u64) {
    state := cpu.disable_interrupts()
    defer cpu.restore_interrupts(state)
    timer_start(&current.timer, delay_us, wake_sleeper)
    current.state = .Blocked
    run_next()
}

@(private = "file")
wake_sleeper :: proc "contextless" (t: ^Timer) {
    make_ready(runtime.container_of(t, Thread, "timer"))
}

// Called once at startup: with no timer pending, the alarm still comes at
// least once an hour.
@(private)
init_timer_queue :: proc "contextless" () {
    plan_alarm()
}

// Pending timers, sorted by deadline; equal deadlines in the order they were started.
@(private = "file") timers: ^Timer

// At most this far ahead: the alarm's interrupt reads the clock, and now_us
// needs that once per wrap of the hardware count (every 71 minutes).
@(private = "file") MAX_ALARM_US :: 3_600_000_000 // 1 hour

// Sets the hardware alarm for the first timer. Call with interrupts masked.
@(private = "file")
plan_alarm :: proc "contextless" () {
    delay: u64 = MAX_ALARM_US
    if timers != nil {
        now := now_us()
        delay = timers.deadline > now ? min(timers.deadline - now, MAX_ALARM_US) : 1 // passed: at once
    }
    hal.set_alarm(u32(delay), on_alarm)
}

// Runs the timers that were due when the interrupt began. One that a callback
// restarts with a short delay waits for the next interrupt, so threads get to
// run in between.
@(private = "file")
on_alarm :: proc "contextless" () {
    now := now_us()
    for timers != nil && timers.deadline <= now {
        t := timers
        remove_timer(t)
        t.callback(t)
    }
    plan_alarm()
}

// link points at the pointer to change: the list's start, or a timer's next.
@(private = "file")
insert_timer :: proc "contextless" (t: ^Timer) {
    link := &timers
    for link^ != nil && link^.deadline <= t.deadline {
        link = &link^.next
    }
    t.next = link^
    link^ = t
    t.pending = true
}

@(private = "file")
remove_timer :: proc "contextless" (t: ^Timer) {
    link := &timers
    for link^ != t {
        link = &link^.next
    }
    link^ = t.next
    t.next = nil
    t.pending = false
}
