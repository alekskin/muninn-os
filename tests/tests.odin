// SPDX-License-Identifier: GPL-3.0-or-later

// The kernel's tests: a program of its own, built instead of main/ with
// ./build.sh --tests. Each test asserts its result, so a failure ends the run
// there. ./test.sh runs everything and checks the output.
package tests

import "../kernel"
import "platform:hal"

// Entry from start.S.
@(export)
kmain :: proc "c" () -> ! {
    context = kernel.start()

    when FAULT_TEST != "" {
        fault_test()
        kernel.println("the fault test didn't fault")
    } else {
        clock_test()
        alarm_test()
        interrupt_mask_test()
        alarm_replace_test()
        slice_test()
        slice_rest_test()
        slice_join_test()
        priority_test()
        timer_test()
        timeout_test()
        timeout_queue_test()
        semaphore_count_test()
        semaphore_order_test()
        semaphore_signal_test()
        blocking_test()
        preemption_test()
        wait_for_interrupt_test()
        sleep_test()
        idle_test() // ends the run
    }
    hal.halt(0)
}
