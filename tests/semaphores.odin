// SPDX-License-Identifier: GPL-3.0-or-later
package tests

import "base:intrinsics"

import "../kernel"

// A semaphore with 2 units: the first two get one at once, the third times
// out. A unit released while nobody waits is kept for the next one.
semaphore_count_test :: proc() {
    s := &counted
    assert(kernel.semaphore_acquire(s, 0), "the first unit wasn't there")
    assert(kernel.semaphore_acquire(s, 0), "the second unit wasn't there")
    assert(!kernel.semaphore_acquire(s, 1000), "a third unit appeared")
    kernel.semaphore_release(s)
    assert(s.count == 1, "a unit nobody waited for was lost")
    assert(kernel.semaphore_acquire(s, 0), "the released unit wasn't there")
    kernel.println("semaphore count: ok")
}

@(private = "file") counted := kernel.Semaphore{count = 2}

// Four threads wait, in the order A B C D, with the priorities below. Main
// releases four units and notes 'r' after each. Each release must wake the
// most important waiter (equal ones in order of arrival), and that thread,
// more important than main, must run before main goes on.
semaphore_order_test :: proc() {
    for &t, i in waiters {
        kernel.thread_create(&t, "waiter", PRIORITIES[i], waiter_stacks[i][:], run_waiter)
    }
    for _ in 0 ..< len(waiters) {
        kernel.semaphore_release(&ordered)
        log_letter('r')
    }
    result := string(log[:logged])
    kernel.print("semaphore order: ")
    kernel.println(result)
    assert(result == "BrDrArCr", "waiters woke in the wrong order, or didn't run at once")
}

@(private = "file") PRIORITIES := [4]int{18, 20, 18, 19}

@(private = "file")
run_waiter :: proc() {
    i := started
    started += 1
    kernel.semaphore_acquire(&ordered, kernel.FOREVER)
    log_letter('A' + u8(i))
}

@(private = "file")
log_letter :: proc(letter: u8) {
    log[logged] = letter
    logged += 1
}

@(private = "file") ordered:       kernel.Semaphore
@(private = "file") waiters:       [4]kernel.Thread
@(private = "file") waiter_stacks: [4][kernel.MIN_STACK_SIZE]u8
@(private = "file") started:       int
@(private = "file") log:           [8]u8
@(private = "file") logged:        int

// An interrupt releases SIGNALS units, at uneven moments; a thread acquires each.
// None may get lost, whether it comes while the thread waits or while it works.
SIGNALS :: 2000

semaphore_signal_test :: proc() {
    kernel.thread_create(&receiver, "receiver", kernel.PRIORITY_MAIN + 1, receiver_stack[:], run_receiver)
    kernel.timer_start(&timer, 1, on_timer)
    start := kernel.now_us()
    for receiver.state != .Finished && kernel.now_us() - start < 1_000_000 {
        kernel.sleep(1000)
    }
    kernel.print("semaphore signals: released ")
    kernel.print_uint(releases)
    kernel.print(", received ")
    kernel.print_uint(received)
    kernel.println()
    assert(received == SIGNALS, "signals got lost")
    assert(releases == SIGNALS && signals.count == 0, "a release counted more than once")
}

@(private = "file")
run_receiver :: proc() {
    for received < SIGNALS {
        kernel.semaphore_acquire(&signals, kernel.FOREVER)
        for i in 0 ..< received % 53 { // work for a varying while
            intrinsics.volatile_store(&spin, i)
        }
        received += 1
    }
}

@(private = "file")
on_timer :: proc "contextless" (t: ^kernel.Timer) {
    kernel.semaphore_release(&signals)
    releases += 1
    if releases < SIGNALS do kernel.timer_start(t, u64(1 + releases % 11), on_timer)
}

@(private = "file") signals:        kernel.Semaphore
@(private = "file") receiver:       kernel.Thread
@(private = "file") receiver_stack: [2048]u8
@(private = "file") timer:          kernel.Timer
@(private = "file") releases:       u32
@(private = "file") received:       u32
@(private = "file") spin:           u32
