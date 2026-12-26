// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "base:runtime"

import "arch:cpu"
import "platform:hal"

// The kernel is a library: a program (main/, tests/) calls this first in its
// kmain. The calling code goes on as the thread "main", with interrupts on.
// The result is the Odin `context` to run it with.
start :: proc "contextless" () -> runtime.Context {
    hal.init_memory() // MMU, caches and exception vectors

    context = kernel_context()
    init_threads()
    hal.init_interrupts()
    hal.init_timers()
    init_timer_queue()
    cpu.enable_interrupts()
    return context
}

// Odin's hidden `context`, for code that has no caller to pass one: a
// program's kmain and the start of every thread.
kernel_context :: proc "contextless" () -> runtime.Context {
    c := runtime.default_context()
    c.assertion_failure_proc = assertion_failure
    c.random_generator = {} // its state is thread-local, which we don't support yet
    return c
}
