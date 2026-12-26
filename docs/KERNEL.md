# Kernel design

The decisions behind the MuninnOS kernel, and why. Code follows this document; when a decision
changes, this document changes first.

What the kernel must serve:
- **Audio must never stutter.** A decoder thread has to refill the sound buffer before it runs
  dry: a soft deadline, with some slack from the buffer size.
- **The UI must react immediately** to the click wheel.
- **The disk is slow:** a spinning hard drive, about a second to spin up.
- **Battery life:** the CPU must sleep whenever there is nothing to do.
- One CPU core (216 MHz), 64 MB SDRAM, 256 KB fast on-chip RAM (IRAM).

## 1. Privilege and memory protection
- **Everything runs privileged (SVC mode), in one address space.** Kernel, drivers and apps are
  one program; a "system call" is a plain function call. All code is ours and nothing untrusted
  runs, so a user/kernel split would cost a lot (system-call interfaces, per-process memory,
  copying across the boundary) for little gain.
- **The MMU is used as a safety net**, where the CPU has one. It's needed for the caches anyway,
  so the protection is just attributes in the page table, at no run-time cost:
  - **code is read-only:** a stray write into code faults instead of corrupting an instruction;
  - **page 0 is unmapped:** a null-pointer access faults on the spot instead of silently reading
    garbage or corrupting low memory. This needs the vector table at the high address
    `0xFFFF0000`.
- **Device registers are mapped 1:1 (virtual = physical) and uncached, unbuffered:** every
  register access reaches the device immediately and in order.
- **The kernel must not depend on the MMU to be correct.** The protection only catches bugs
  earlier. On a CPU without an MMU the same kernel runs without the safety net. MMU setup lives
  in the CPU layer (`arch/`).

## 2. Scheduling
- **Preemptive, fixed priorities, 32 levels.** The highest-priority ready thread always runs. A
  thread woken by an interrupt takes over at once if its priority is higher than the running
  thread's. The audio thread is protected by design, not by every other thread remembering to
  yield. One bit per level in a 32-bit mask: `clz` finds the highest ready level in one
  instruction. A bigger
  number is more important; 0 is for the idle thread, and the thread "main" has 16.
- **Round-robin among ready threads of equal priority**, with a time slice of a few milliseconds
  (a slice much shorter than that would spend too much time switching).
  - A slice is a maximum: a thread that waits gives up the rest of it.
  - With only one ready thread at a level there is no slicing at all.
- **Preemption keeps a thread's place:** a thread preempted by a higher priority stays first in
  line for its level and later gets the rest of its slice. Time used by higher priorities counts
  against no thread of the lower level, so equal threads get equal CPU time among themselves.

Thread states: **running** (has the CPU), **ready** (wants the CPU, waiting for its turn),
**blocked** (waiting for an event or a time, and not considered until it arrives).

## 3. Time
- **Thread code works in microseconds** (`sleep`, timeouts) and never sees how the kernel
  implements them.
- **The clock:** a free-running 1 MHz hardware counter, extended by the kernel to a **64-bit
  microsecond count** so it never wraps (a 32-bit count wraps after about 71 minutes).
- **Every wait becomes an absolute deadline** when it starts: `deadline = now + timeout`. Deadlines
  of different threads are then directly comparable.
- **Timer queue:** blocked threads with a deadline sit in a list sorted by deadline. The entry
  lives in the thread's own record, so sleeping never allocates. A sorted linked list is enough
  for a few dozen threads.
- **Planned alarm, no periodic tick.** A one-shot hardware timer is set for the earliest of: the
  first deadline in the timer queue, and the end of the running thread's time slice. It's
  reprogrammed only when that earliest moment changes: a new earliest deadline, the first entry
  firing, or the first entry cancelled (a timeout whose event came first). Between those moments
  the CPU isn't interrupted at all, which is what saves battery when idle.
- **Edge case:** when the alarm is set, the deadline may already have passed. It's then set as
  the smallest delay, 1 µs, never as a negative one, so its callback still runs in the timer
  interrupt like every other. That relies on the platform's alarm counting each delay from zero,
  so even a tiny one fires. An alarm that compares a running counter against a target value
  could miss a target that has already gone by, and would need that case handled differently.

## 4. Interrupts
- **Minimal handlers:** acknowledge the device (an unacknowledged interrupt fires again at once:
  an interrupt storm), take the data, wake the waiting thread. The real work runs in that thread,
  under the normal priority rules.
- **After a handler:** if it woke a thread with a higher priority than the interrupted one, switch
  to it; otherwise return to the interrupted thread.
- **No nesting:** handlers are short, so an interrupt waits for the current handler to finish.
- **FIQ is reserved for audio; whether audio uses it is decided with the audio driver.** FIQ
  is the right tool if the CPU must feed the sound hardware sample by sample; with DMA, audio
  needs one interrupt per buffer and a normal IRQ is enough. FIQ lives outside the kernel: it's
  never masked by kernel code, its handler never calls the kernel and only moves data, so either
  choice leaves the kernel unchanged.
- The interrupt controller tells the kernel which device line fired; the device's own registers
  tell its driver the details.

## 5. Synchronisation
- **One internal mechanism, the wait queue:** a list of threads blocked on one thing. Every
  primitive below is a wait queue plus a rule for whom to wake, so the delicate part (blocking and
  waking safely while interrupts happen) is written once.
- **Semaphore:** a counter; "wait until it's above zero, then take one". For "something happened"
  signals, e.g. from an interrupt handler to its driver thread.
- **Mutex, with priority inheritance:** exclusive access to shared data, with an owner. While a
  thread holds a mutex that a higher-priority thread waits for, it runs at that higher priority,
  so a medium-priority thread can't keep the high one waiting indefinitely (priority inversion).
- **Message queue:** sends data from one thread to another, by value (fixed-size entries; an
  entry can be a pointer). Data that is sent rather than shared needs no lock. Request/reply
  ("send and wait until handled") is built from a queue and a semaphore.
- Not provided until a real need appears: event flags, condition variables.

## 6. Memory
- **Kernel objects are static or come from fixed-size pools; the kernel has no heap.**
  - Static (global variables): objects known at build time, such as the threads and their
    stacks. Every byte is visible in the linker map and nothing can fail at run time.
    A thread's record and stack belong to the code that creates it (globals passed to
    `thread_create`); the kernel links every thread into its own list. The boot flow becomes
    the thread "main", on the boot stack.
    Timer records belong to their user the same way: a global, or a field inside another
    record (each thread has one built in, for `sleep`). Starting a timer can't fail, and a pool
    of timers could still be built on top if something ever needs many short-lived ones.
  - Pools: objects created and destroyed at run time (messages). A pool is an array of
    equal slots: constant-time allocation, no fragmentation, a fixed maximum count.
  - A general heap is avoided in the kernel: free memory fragments over days of uptime, allocation
    time is unpredictable, and every kernel path would need an out-of-memory branch.
- **Apps get heaps later**, through Odin's `context.allocator`; e.g. an arena per screen, freed
  all at once when the screen closes.
- **Thread stacks have a fixed size.** Stacks grow down, and an overflow corrupts whatever lies
  below, so overflows must be caught:
  - **guard words** first: a known pattern at the bottom of each stack, checked at every thread
    switch. Cheap, but it detects only after the damage and can miss a large jump;
  - **MMU guard pages** once the MMU is up: an unmapped 4 KB page below each stack, so the first
    access past the end faults on the spot. Costs 4 KB per thread; stacks are 4 KB-aligned.

## 7. Placement
- Hot code and data can be placed in IRAM by tagging them `@(link_section=".iram")`; the linker
  script places that section in IRAM and startup copies it there.
- What goes there (candidates: vectors, interrupt path, context switch, audio inner loops) is
  decided by measuring, not guessing.

## 8. Idle
When no thread is ready, an idle thread (the lowest priority) puts the CPU into
wait-for-interrupt. The next interrupt, a device or the alarm, wakes it.

## 9. Odin specifics
- **Each thread gets its own `context`**, built by the kernel when the thread starts, so threads
  are ordinary Odin code and each can have its own allocator and logger. Kernel paths that run
  without a thread (interrupt entry, early boot) use `"contextless"` procedures.
- **The context switch** is assembly. It saves exactly the registers the ARM calling convention
  requires a called function to preserve (`r4`–`r11`, `sp`, `lr`); the rest are already saved by
  the caller.
