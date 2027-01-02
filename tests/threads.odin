// SPDX-License-Identifier: GPL-3.0-or-later
package tests

import "../kernel"

// Long enough that one slice more for one of the threads, which depends on
// where the measurement happens to end, is small against the whole.
SHARE_US :: 500_000
SLICES   :: SHARE_US / kernel.SLICE_US

// Two busy threads of equal priority, never waiting, share the CPU for 500 ms:
// they take turns every time slice (10 ms), and get the same time.
slice_test :: proc() {
    share("time slices", 0)
    assert_same_time()
    assert(handovers >= SLICES - 1 && handovers <= SLICES + 1, "the threads didn't take turns every slice")
}

// The same, while a more important thread keeps interrupting them. A thread it
// interrupts must get the rest of its slice later, so the two still get the
// same time.
slice_rest_test :: proc() {
    share("slices, interrupted", 1)
    assert_same_time()
}

// One thread runs alone at its level, so without slices, until the second one
// joins 5 ms later: from then on they must take turns. (Their times aren't
// compared: the first one rightly gets those 5 ms, and then a whole slice.)
slice_join_test :: proc() {
    share("slices, joining", 2)
    assert(handovers >= SLICES - 2 && handovers <= SLICES + 1, "the threads didn't take turns every slice")
}

@(private = "file")
// part: 0 to 2, each with its own thread records (a finished one can't be reused).
share :: proc(name: string, part: int) {
    counts = {}
    handovers = 0
    last = -1
    started = 0
    joining = part == 2
    end_us = kernel.now_us() + SHARE_US
    if part == 1 {
        kernel.thread_create(&interrupter, "interrupter", kernel.PRIORITY_MAIN + 1, interrupter_stack[:], interrupt_often)
    }
    // Same priority as main: nobody runs until main sleeps.
    for &t, i in sharers[part] {
        kernel.thread_create(&t, "sharer", kernel.PRIORITY_MAIN, sharer_stacks[part][i][:], run_sharer)
    }
    kernel.sleep(SHARE_US + 20_000)

    kernel.print(name)
    kernel.print(": ")
    kernel.print_uint(counts[0])
    kernel.print(" and ")
    kernel.print_uint(counts[1])
    kernel.print(" rounds, ")
    kernel.print_uint(handovers)
    kernel.println(" handovers")
}

// Within 10%: one slice more for one of them is about 4%.
@(private = "file")
assert_same_time :: proc() {
    smaller, bigger := min(counts[0], counts[1]), max(counts[0], counts[1])
    assert(smaller > 0 && bigger - smaller < bigger / 10, "the threads didn't get the same time")
}

@(private = "file")
run_sharer :: proc() {
    i := started
    started += 1
    if joining && i == 1 do kernel.sleep(5000)
    for counts[i] % 256 != 0 || kernel.now_us() < end_us { // reading the clock is slow in the emulator
        counts[i] += 1
        if last != i {
            last = i
            handovers += 1
        }
    }
}

// Every 3 ms, takes the CPU for 1 ms.
@(private = "file")
interrupt_often :: proc() {
    for kernel.now_us() < end_us {
        kernel.sleep(3000)
        busy_until := kernel.now_us() + 1000
        for kernel.now_us() < busy_until {}
    }
}

@(private = "file") sharers:           [3][2]kernel.Thread
@(private = "file") sharer_stacks:     [3][2][kernel.MIN_STACK_SIZE]u8
@(private = "file") interrupter:       kernel.Thread
@(private = "file") interrupter_stack: [kernel.MIN_STACK_SIZE]u8
@(private = "file") counts:            [2]u32
@(private = "file") handovers:         u32
@(private = "file") last:              int
@(private = "file") started:           int
@(private = "file") joining:           bool
@(private = "file") end_us:            u64
