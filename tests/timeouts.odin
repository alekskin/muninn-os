// SPDX-License-Identifier: GPL-3.0-or-later
package tests

import "../kernel"

// Main waits with a timeout and nobody wakes it: the wait ends on time, and
// main is no longer in the queue.
timeout_test :: proc() {
    start := kernel.now_us()
    woken := kernel.block(&lonely_queue, 5000)
    elapsed := kernel.now_us() - start

    kernel.print("timeout: 5 ms took ")
    kernel.print_uint(u32(elapsed))
    kernel.println(" us")
    assert(!woken, "a wait nobody ended didn't time out")
    assert(elapsed >= 5000 && elapsed < 6000, "the timeout came at the wrong time")
    assert(lonely_queue.first == nil, "a timed-out thread stayed in the queue")
}

@(private = "file") lonely_queue: kernel.Thread_Queue

// Five threads wait in one queue, in the order A B C D E. B, D and A time out
// (the middle, the last and then the first of the queue), C and E are woken.
// E also has a timeout, which must not end its wait a second time.
// Each thread notes its letter when its wait ends: lower case for a timeout.
timeout_queue_test :: proc() {
    for &t, i in waiters {
        if i == 4 {
            kernel.sleep(4000) // B, D and A time out meanwhile
        }
        kernel.thread_create(&t, "waiter", kernel.PRIORITY_MAIN + 1, waiter_stacks[i][:], run_waiter)
    }
    assert(kernel.wake_one(&queue), "C wasn't waiting")
    assert(kernel.wake_one(&queue), "E wasn't waiting")
    assert(!kernel.wake_one(&queue), "someone was left in the queue")
    assert(!waiters[4].timer.pending, "a woken thread's timer is still running")
    kernel.sleep(3000) // C and E run; E's old timeout would have run out by now

    ended := string(log[:logged])
    kernel.print("timeouts: ")
    kernel.println(ended)
    assert(ended == "bdaCE", "waits ended in the wrong order or the wrong way")
}

// The timeout of each waiter, in the order they start waiting.
@(private = "file") TIMEOUTS := [5]u64{3000, 1000, kernel.FOREVER, 2000, 2000}

@(private = "file")
run_waiter :: proc() {
    i := started
    started += 1
    woken := kernel.block(&queue, TIMEOUTS[i])
    log[logged] = (woken ? 'A' : 'a') + u8(i)
    logged += 1
}

@(private = "file") waiters:       [5]kernel.Thread
@(private = "file") waiter_stacks: [5][kernel.MIN_STACK_SIZE]u8
@(private = "file") queue:         kernel.Thread_Queue
@(private = "file") started:       int
@(private = "file") log:           [5]u8
@(private = "file") logged:        int
