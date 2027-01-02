// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "base:intrinsics"
import "base:runtime"

import "arch:cpu"

// The most important ready thread always runs; threads of equal priority take
// turns. Priorities go from 0 to 31, bigger = more important.
PRIORITY_LEVELS :: 32 // one bit each in ready_levels
PRIORITY_IDLE   :: 0  // the idle thread only
PRIORITY_MAIN   :: 16 // the thread "main": room for others above and below

// The current thread goes to the back of its level: the end of its time
// slice. Returns when its turn comes again, or at once if it's alone there.
@(private)
yield :: proc() {
    state := cpu.disable_interrupts()
    defer cpu.restore_interrupts(state)
    make_ready(current)
    run_next()
}

// The current thread waits in q, using no CPU, until it's woken or timeout_us
// runs out (FOREVER: no limit). Returns true if woken, false on timeout. Not
// for threads to use directly: semaphores, mutexes etc. are built on it.
// To check a condition first, mask interrupts around both the check and this
// call, or a wake-up in between is missed.
block :: proc(q: ^Thread_Queue, timeout_us: u64) -> bool {
    assert(!in_interrupt, "an interrupt handler can't wait")
    state := cpu.disable_interrupts()
    defer cpu.restore_interrupts(state)
    current.state = .Blocked
    current.waiting_in = q
    current.timed_out = false
    add_by_priority(q, current)
    if timeout_us != FOREVER do timer_start(&current.timer, timeout_us, end_wait)
    run_next()
    return !current.timed_out
}

FOREVER :: max(u64)

// Makes the most important thread waiting in q ready; false if there is none.
// If it's more important than the caller, it runs at once: right away when a
// thread calls this, as soon as the handler returns when an interrupt does.
wake_one :: proc "contextless" (q: ^Thread_Queue) -> bool {
    state := cpu.disable_interrupts()
    defer cpu.restore_interrupts(state)
    if q.first == nil do return false
    t := take_first(q)
    t.waiting_in = nil
    timer_stop(&t.timer)
    make_ready(t)
    if !in_interrupt {
        context = kernel_context()
        preempt()
    }
    return true
}

// The timer of a thread waiting with a timeout ran out: it leaves the queue.
@(private = "file")
end_wait :: proc "contextless" (timer: ^Timer) {
    t := runtime.container_of(timer, Thread, "timer")
    remove(t.waiting_in, t)
    t.waiting_in = nil
    t.timed_out = true
    make_ready(t)
}

@(private) current: ^Thread

// A thread has just become ready. If it's more important than the current one,
// it runs now; the current one stays first in line at its own level.
@(private)
preempt :: proc() {
    state := cpu.disable_interrupts()
    defer cpu.restore_interrupts(state)
    if ready_levels >> u32(current.priority + 1) == 0 do return // nobody above us
    current.state = .Ready
    add_first(&ready[current.priority], current)
    ready_levels |= 1 << u32(current.priority)
    run_next()
}

// To the back of its level, with a fresh time slice for its next turn.
@(private)
make_ready :: proc "contextless" (t: ^Thread) {
    // NOTE: does nothing today. Only yield passes the current thread, and only
    // when its slice has run out, so the slice timer has already fired. Needed
    // if yield is ever called in the middle of a slice; otherwise remove it.
    if t == current do timer_stop(&slice_timer) // its turn is over: nothing to keep
    t.state = .Ready
    t.slice_left = SLICE_US
    add_last(&ready[t.priority], t)
    ready_levels |= 1 << u32(t.priority)
    if t != current && t.priority == current.priority do start_slice()
}

// Switches to the first thread of the highest non-empty level. The current
// thread must already be where it belongs: in a queue, or finished. Call with
// interrupts masked: handlers change the queues too. The next thread goes on
// with its own interrupt state: it restores it after its own call of this.
@(private)
run_next :: proc() {
    check_guard(current)
    stop_slice()
    assert(ready_levels != 0, "no thread left to run, not even idle")
    level := 31 - intrinsics.count_leading_zeros(ready_levels)
    next := take_first(&ready[level])
    if ready[level].first == nil {
        ready_levels &~= 1 << level
    }

    previous := current
    next.state = .Running
    current = next
    start_slice()
    if next != previous {
        cpu.switch_context(&previous.sp, next.sp)
    }
}

// Runs when no other thread can: the CPU sleeps until the next interrupt.
@(private)
run_idle :: proc() {
    for {
        cpu.wait_for_interrupt()
    }
}

// Time slices: while other threads wait at the running thread's level, the
// slice timer counts down what's left of its slice. When it runs out, the
// thread goes to the back of its level. Time taken by more important threads
// doesn't count: a preempted thread gets the rest of its slice later.
SLICE_US :: 10_000

@(private = "file") slice_timer:   Timer
@(private = "file") slice_started: u64  // when the slice timer was last started
@(private)          slice_over:    bool // set by the slice timer, for kernel_irq

// Starts the slice timer, if another thread waits at the current one's level.
@(private = "file")
start_slice :: proc "contextless" () {
    if ready[current.priority].first == nil || slice_timer.pending do return
    slice_started = now_us()
    timer_start(&slice_timer, current.slice_left, end_slice)
}

// Stops the slice timer; the current thread keeps what's left of its slice.
@(private = "file")
stop_slice :: proc "contextless" () {
    if !timer_stop(&slice_timer) do return
    used := now_us() - slice_started
    current.slice_left -= min(used, current.slice_left)
}

@(private = "file")
end_slice :: proc "contextless" (t: ^Timer) {
    slice_over = true
}

@(private = "file") ready:        [PRIORITY_LEVELS]Thread_Queue
@(private) ready_levels: u32 // one bit per priority: set if its queue isn't empty

// Threads in line, linked through their records. A thread is in at most one
// queue at a time: ready (in order of arrival), or waiting for something (by
// priority, then in order of arrival).
Thread_Queue :: struct {
    first, last: ^Thread,
}

@(private)
add_last :: proc "contextless" (q: ^Thread_Queue, t: ^Thread) {
    t.next = nil
    if q.first == nil {
        q.first = t
    } else {
        q.last.next = t
    }
    q.last = t
}

@(private)
add_first :: proc "contextless" (q: ^Thread_Queue, t: ^Thread) {
    t.next = q.first
    if q.first == nil {
        q.last = t
    }
    q.first = t
}

// Into a wait queue: behind every thread of the same or a higher priority.
@(private = "file")
add_by_priority :: proc "contextless" (q: ^Thread_Queue, t: ^Thread) {
    if q.first == nil || q.first.priority < t.priority {
        add_first(q, t)
        return
    }
    before := q.first
    for before.next != nil && before.next.priority >= t.priority do before = before.next
    t.next = before.next
    before.next = t
    if t.next == nil do q.last = t
}

// t must be in q.
@(private)
remove :: proc "contextless" (q: ^Thread_Queue, t: ^Thread) {
    if q.first == t {
        take_first(q)
        return
    }
    before := q.first
    for before.next != t do before = before.next
    before.next = t.next
    if q.last == t do q.last = before
    t.next = nil
}

// The queue must not be empty.
@(private)
take_first :: proc "contextless" (q: ^Thread_Queue) -> ^Thread {
    t := q.first
    q.first = t.next
    t.next = nil
    return t
}
