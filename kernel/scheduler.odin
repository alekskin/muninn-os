// SPDX-License-Identifier: GPL-3.0-or-later
package kernel

import "base:intrinsics"

import "arch:cpu"

// The most important ready thread always runs; threads of equal priority take
// turns. Priorities go from 0 to 31, bigger = more important.
PRIORITY_LEVELS :: 32 // one bit each in ready_levels
PRIORITY_IDLE   :: 0  // the idle thread only
PRIORITY_MAIN   :: 16 // the thread "main": room for others above and below

// Lets the other ready threads of the same priority run first. Returns when
// this thread's turn comes again, or at once if there are none.
yield :: proc() {
	make_ready(current)
	run_next()
}

@(private) current: ^Thread

// A thread has just become ready. If it's more important than the current one,
// it runs now; the current one stays first in line at its own level.
@(private)
preempt :: proc() {
	if ready_levels >> u32(current.priority + 1) == 0 {
		return // nobody above us
	}
	current.state = .Ready
	add_first(&ready[current.priority], current)
	ready_levels |= 1 << u32(current.priority)
	run_next()
}

@(private)
make_ready :: proc(t: ^Thread) {
	t.state = .Ready
	add_last(&ready[t.priority], t)
	ready_levels |= 1 << u32(t.priority)
}

// Switches to the first thread of the highest non-empty level. The current
// thread must already be where it belongs: back in a queue, or finished.
@(private)
run_next :: proc() {
	check_guard(current)
	assert(ready_levels != 0, "no thread left to run, not even idle")
	level := 31 - intrinsics.count_leading_zeros(ready_levels)
	next := take_first(&ready[level])
	if ready[level].first == nil {
		ready_levels &~= 1 << level
	}

	previous := current
	next.state = .Running
	current = next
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

@(private = "file") ready:        [PRIORITY_LEVELS]Thread_Queue
@(private = "file") ready_levels: u32 // one bit per priority: set if its queue isn't empty

// Threads in line, linked through their records. A thread is in at most one
// queue at a time.
@(private)
Thread_Queue :: struct {
	first, last: ^Thread,
}

@(private)
add_last :: proc(q: ^Thread_Queue, t: ^Thread) {
	t.next = nil
	if q.first == nil {
		q.first = t
	} else {
		q.last.next = t
	}
	q.last = t
}

@(private)
add_first :: proc(q: ^Thread_Queue, t: ^Thread) {
	t.next = q.first
	if q.first == nil {
		q.last = t
	}
	q.first = t
}

// The queue must not be empty.
@(private)
take_first :: proc(q: ^Thread_Queue) -> ^Thread {
	t := q.first
	q.first = t.next
	t.next = nil
	return t
}
