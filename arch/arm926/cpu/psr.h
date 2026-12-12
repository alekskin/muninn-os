/* SPDX-License-Identifier: GPL-3.0-or-later */
/*
 * psr.h: CPSR/SPSR mode numbers and mask bits (ARM ARM, "Program status
 * registers"), and the CP15 control register bits we use. For assembly files.
 */
#ifndef PSR_H
#define PSR_H

#define MODE_USR  0x10
#define MODE_FIQ  0x11
#define MODE_IRQ  0x12
#define MODE_SVC  0x13
#define MODE_ABT  0x17
#define MODE_UND  0x1B
#define MODE_SYS  0x1F
#define MODE_MASK 0x1F

#define PSR_I     0x80    /* 1 = IRQ masked */
#define PSR_F     0x40    /* 1 = FIQ masked */

/* CP15 c1, the control register (also in cpu.odin) */
#define CR_M      (1 << 0)    /* MMU on */
#define CR_A      (1 << 1)    /* alignment fault checking */
#define CR_C      (1 << 2)    /* data cache on */
#define CR_S      (1 << 8)    /* system protection: with R = 0, AP 00 = read-only */
#define CR_R      (1 << 9)    /* ROM protection */
#define CR_I      (1 << 12)   /* instruction cache on */
#define CR_V      (1 << 13)   /* 1 = vectors at 0xFFFF0000, 0 = at 0x00000000 */

#endif
