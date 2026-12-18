// SPDX-License-Identifier: GPL-3.0-or-later
package tests

import "../kernel"

// Threads a and b each count to THREAD_TEST_ROUNDS, yielding after every step.
// If they take turns, every step comes right after a step of the other thread:
// 2 × THREAD_TEST_ROUNDS handovers.
THREAD_TEST_ROUNDS :: 1000

thread_test :: proc() {
    kernel.thread_create(&thread_a, "a", kernel.PRIORITY_MAIN, stack_a[:], counter_a)
    kernel.thread_create(&thread_b, "b", kernel.PRIORITY_MAIN, stack_b[:], counter_b)
    for thread_a.state != .Finished || thread_b.state != .Finished {
        kernel.yield()
    }

    kernel.print("threads: a ")
    kernel.print_uint(count_a)
    kernel.print(", b ")
    kernel.print_uint(count_b)
    kernel.print(", handovers ")
    kernel.print_uint(handovers)
    kernel.println()

    assert(count_a == THREAD_TEST_ROUNDS, "thread a didn't finish counting")
    assert(count_b == THREAD_TEST_ROUNDS, "thread b didn't finish counting")
    assert(handovers == 2 * THREAD_TEST_ROUNDS, "the threads didn't take turns")
}

@(private = "file") thread_a, thread_b: kernel.Thread
@(private = "file") stack_a, stack_b:   [4096]u8
@(private = "file") count_a, count_b:   u32
@(private = "file") handovers:          u32
@(private = "file") last_counter:       ^u32

@(private = "file")
counter_a :: proc() {
    count_to(&count_a)
}

@(private = "file")
counter_b :: proc() {
    count_to(&count_b)
}

@(private = "file")
count_to :: proc(count: ^u32) {
    for count^ < THREAD_TEST_ROUNDS {
        if last_counter != count {
            handovers += 1
        }
        last_counter = count
        count^ += 1
        kernel.yield()
    }
}
