// SPDX-License-Identifier: GPL-3.0-or-later
package tests

import "../kernel"

@(private = "file") PRIORITY_BOSS :: 31
@(private = "file") PRIORITY_H    :: 25
@(private = "file") PRIORITY_C    :: 20
@(private = "file") PRIORITY_D    :: 20
@(private = "file") PRIORITY_A    :: kernel.PRIORITY_MAIN

// Each thread writes a letter for every step it takes; the order must be
//   B        boss creates a, c and d, but is more important: it ends first
//   c h c    c (created before d) creates the more important h, which runs at
//            once; then c goes on, not d, which is next in line
//   d c d    c yields to d, and d to c: equal priority
//   m a      main and a are equal, but main was interrupted, not yielding: it
//            keeps its place in front of a until it yields itself
priority_test :: proc() {
    kernel.thread_create(&boss, "boss", PRIORITY_BOSS, boss_stack[:], run_boss)
    log_step('m')
    kernel.yield()

    result := string(steps[:step_count])
    kernel.print("priorities: ")
    kernel.println(result)
    assert(result == "Bchcdcdma", "threads ran in the wrong order")
}

@(private = "file")
run_boss :: proc() {
    kernel.thread_create(&a, "a", PRIORITY_A, a_stack[:], run_a)
    kernel.thread_create(&c, "c", PRIORITY_C, c_stack[:], run_c)
    kernel.thread_create(&d, "d", PRIORITY_D, d_stack[:], run_d)
    log_step('B')
}

@(private = "file")
run_a :: proc() {
    log_step('a')
}

@(private = "file")
run_c :: proc() {
    log_step('c')
    kernel.thread_create(&h, "h", PRIORITY_H, h_stack[:], run_h)
    log_step('c')
    kernel.yield()
    log_step('c')
}

@(private = "file")
run_d :: proc() {
    log_step('d')
    kernel.yield()
    log_step('d')
}

@(private = "file")
run_h :: proc() {
    log_step('h')
}

@(private = "file")
log_step :: proc(letter: u8) {
    steps[step_count] = letter
    step_count += 1
}

@(private = "file") steps:      [16]u8
@(private = "file") step_count: int

@(private = "file") boss, a, c, d, h:                                kernel.Thread
@(private = "file") boss_stack, a_stack, c_stack, d_stack, h_stack: [2048]u8
