# Hardware: iPod classic 6th gen (MB150)

What we know about the hardware, and how sure we are. Confidence tags:
- **[device]**: verified on the real iPod.
- **[observed]**: observed from software running on this hardware (register traces, values), not
  yet exercised by our own code.
- **[unverified]**: believed true, still to check.

When our own code confirms a fact, upgrade its tag and note how it was checked.

## The device
| | |
|---|---|
| Model | iPod classic 6th gen, MB150, hardware id `0x13` [device] |
| SoC | Samsung **S5L8702** |
| CPU | ARM926EJ-S, **ARMv5TE**, ARM + Thumb-1, MMU, I/D caches, **no hardware divide** |
| Clock | 216 MHz CPU after PLL setup (see "Clocks") [observed] |
| RAM | 64 MB SDRAM [observed] |
| On-chip RAM | 256 KB IRAM (2 × 128 KB) [observed] |
| Display | 320 × 240, 16-bit colour [observed] |
| Storage | hard drive over ATA (CE-ATA) [observed] |
| Audio codec | Cirrus Logic CS42L55 (I2S for audio + I2C for control) [unverified] |
| Power | PMU chip on I2C0 (battery, charging, power rails, hold switch) [observed] |
| Boot flash | 1 MB SPI NOR [device] |

## Memory map
| Range | What |
|---|---|
| `0x00000000` | Exception vectors. After tethered DFU (MMU off): **not writable, not IRAM0** (writes are silently ignored; most likely the boot ROM) [device: probe, 2026-12-11]. IRAM0 may appear here only after a remap done by the normal boot loader [unverified]; the emulator always shows IRAM0 here |
| `0x08000000`–`0x0BFFFFFF` | SDRAM, 64 MB, cached view [observed] |
| `0x88000000` | Same SDRAM, uncached view (bit 31 set) [observed] |
| `0x22000000`–`0x2201FFFF` | IRAM0, 128 KB [observed] |
| `0x22020000`–`0x2203FFFF` | IRAM1, 128 KB; the top 256 bytes hold the boot ROM's SysInfo block [observed] |
| `0x24000000` | NOR flash mapping, 1 MB [observed] |
| `0x38000000`–`0x3FFFFFFF` | Peripherals (map as one uncached identity region) [observed] |

### Peripheral base addresses [observed unless noted]
| Base | Block | Notes |
|---|---|---|
| `0x38000000` | SHA-1 engine | |
| `0x38100000` | MIU (SDRAM controller) | don't reprogram while SDRAM is running (see "Clocks") |
| `0x38200000` | DMA controller 0 (PL080-style) | |
| `0x38300000` | LCD controller | |
| `0x38400000` | USB OTG controller | |
| `0x38500000` | SM1 | audio-engine related [unverified] |
| `0x38700000` | ATA (hard drive) | |
| `0x38900000` | Display pipe | [unverified] |
| `0x38B00000` | SDCI (CE-ATA) | |
| `0x38C00000` | AES engine | uses keys fused into the chip |
| `0x38E00000` / `0x38E01000` | VIC0 / VIC1 interrupt controllers | |
| `0x39000000` | Audio DSP registers | [unverified] |
| `0x39200000` | LCD framebuffer windows | [unverified] |
| `0x39900000` | DMA controller 1 | |
| `0x3C200000` | Click wheel | |
| `0x3C300000` | SPI0, which the NOR flash is on | another SPI block may be at `0x3CD00000`: to reconcile |
| `0x3C500000` | Clock/power controller | |
| `0x3C600000` | I2C0 (PMU, codec) | |
| `0x3C700000` | Timers | |
| `0x3C800000` | Watchdog | |
| `0x3CA00000` | I2S (audio out) | |
| `0x3CC00000` | UARTs | likely ESP32 link via the dock connector |
| `0x3CE00000` | ADC | |
| `0x3CF00000` | GPIO | |
| `0x3D100000` | Chip ID | |
| `0x3D200000` | RTC | |

### Interrupt numbers (VIC) [unverified]
Timer32 7 · Timer 8 · SPI0–2 9–11 · LCD 14 · DMA0 16 · DMA1 17 · SM1 18 · USB 19 · NAND 20 ·
I2C0 21 · I2C1 22 · Wheel 23 · UART0–4 24–28 · ATA 29 · AES 39 · SHA 40 · MMC 44.

## Clocks [observed]
After power-on the PLL isn't at full speed; the NOR bootloader configures it. Sequence it writes,
in order:

1. `CLKCON0 = 0`, `CLKCON1 = 0`
2. `PLLMODE = 0x7`, then `0x30`; `PLLMOD2 = 0`
3. `PLLPMS2 = 0x01002401`, `PLLCNT2 = 0x7e90`
4. `PLLMODE = 0x34`, wait for `PLLLOCK` bit 2, then `PLLMODE = 0x40034`
5. `CLKCON1 = 0x404101`, `CLKCON0 = 0x3000`
6. `CLKCON2 = CLKCON3 = 0x80008000`, `CLKCON4 = CLKCON5 = 0x8000`
7. `PWRCON0 = 0x2007cd45`, `PWRCON1 = 0x3efc9` (clock gates)

Decoded result: PLL2 = 12 MHz oscillator × 36 / 1 / 2 = **216 MHz**. CPU 216 MHz,
AHB 108 MHz, APB 108 MHz. "EClk" stays at **12 MHz** from the oscillator; it feeds the
microsecond timer (timer E) and SDRAM refresh.

- Registers written at `0x3C500000` + {`0x00, 0x04, 0x08, 0x10, 0x14, 0x28, 0x38, 0x44, 0x60`};
  name↔offset mapping still to be pinned down.
- **`PWRCON1` is `0x3C50004C`**: bit 4 = I2C0 clock gate.
- **The PLL switch glitches the CPU/bus clock: run it from IRAM, not SDRAM** [device: code doing this ran].
- The SDRAM controller (MIU) must be programmed *after* the clock. Reprogramming MIU timing on a
  running SDRAM **kills it** [device: black screen].

## CPU state at entry (tethered DFU) [device: probe, 2026-12-11]
- MMU **off**, data cache **off**, instruction cache **off** (CP15 c1 M, C, I all 0).
- Address 0 is not writable RAM (see the memory map).
- Speed: a 2-instruction count-down loop (`subs`/`bne`) runs about 5 million rounds per second
  from uncached SDRAM.
- With our MMU and caches on, the same loop runs about 63 million rounds per second, roughly 13
  times faster [device: probe, 2026-12-12; hand-timed]. At about 4 cycles per round, that fits
  a CPU clock of about 216 MHz: the CPU already runs at full speed after DFU, and the uncached
  loop costs about 45 cycles per round [inferred].
- With our MMU on, exceptions go through our vector page at `0xFFFF0000`, and the peripheral
  mapping (uncached, unbuffered) works for the reset registers [device: probe, 2026-12-12].

## Reset and watchdog
- **Software reset:** write `0xAA5` to `SWRCON` = `0x3C500050` (write `0` to `WDTCON` first). [device]
- **Watchdog:** `WDTCON` at `0x3C800000`, counter at `+4`. `WDTCON = 0x100000` = immediate reset
  [unverified]. Timeout/prescaler semantics unknown: needed for self-rebooting test images.

## Interrupt controllers [observed]
- **[device: alarm test, 2026-12-12]** timer F's interrupt reaches the CPU through VIC0 line 7,
  with the setup below: 10,000 alarms of 1 ms, each acknowledged through `TSTAT`, took about
  10 s (hand-timed).
- Two ARM PL192-type VICs: VIC0 `0x38E00000` (lines 0–31) and VIC1 `0x38E01000` (lines 32–63,
  chained into VIC0). Registers: `IRQSTATUS` +0x000 (active and enabled lines), `INTSELECT`
  +0x00C (1 = FIQ), `INTENABLE` +0x010 and `INTENCLEAR` +0x014 (write 1s), `VICADDRESS` +0xF00
  (a write ends the "being served" state; may be left set by the boot ROM).
- The status bit stays set as long as the device holds its line: each handler must clear the
  device's own interrupt status.

## Timers [observed]
- **[device: alarm test, 2026-12-12]** timers E and F configured as below (clock gate on, ÷1 of
  the 12 MHz crystal, `PRE` = 11) count at about 1 MHz, and `TSTAT` bits 18–16 acknowledge F.
- Eight timers A–H. A–D are 16-bit, their interrupt status in their own `CON` (bits 16–18),
  interrupt line 8. E–H are 32-bit, status in `TSTAT`, interrupt line 7.
- Per timer (A at +0x00, stride 0x20; E at +0xA0, F at +0xC0): `CON` +0x00 (bits 14–12 interrupt
  enables INTOVF/INT1/INT0, bits 10–8 clock select (4 = ÷1, E–H only), bit 6 = 12 MHz crystal
  as source, bits 5–4 mode, 0 = interval), `CMD` +0x04 (bit 0 start, bit 1 clear: counter to 0
  and load DATA0), `DATA0` +0x08 (INT0 when the count reaches it, then restart), `PRE` +0x10
  (divide by PRE + 1), `CNT` +0x14 (counts up).
- Clock gate of the timer block: `PWRCON1` `0x3C50004C` bit 5, 0 = clock on.
- Base `0x3C700000`. Timer E is the free-running **1 MHz microsecond counter**: `TECON` +0xA0
  (source EClk), `TECMD` +0xA4, `TEDATA0` +0xA8, `TEPRE` +0xB0 (prescaler 11 → 12 MHz/12).
- `TSTAT` `0x3C700118`: interrupt status of E–H, 3 bits each (E 26–24, F 18–16, G 10–8, H 2–0),
  write-1-to-clear. Emulator: without this acknowledgement the IRQ storms and nothing else runs.
- `0x3C710000`: read alias of the pending status of the 32-bit timers. Ack by reading it and
  writing the value to `TSTAT`. Not acking = **interrupt storm**.

## I2C0 [observed]
- Base `0x3C600000`. Control `IICCON` +0x00, data `IICDS`, `IIC10` +0x10 (idle status).
- Idle config: clock gate on, wait for `IIC10` idle, `IICCON = 0x184`.
- **Protocol subtlety:** one interrupt per byte. Writing `IICCON` back with bit 4 set = "clear
  IRQ / resume". A write while the previous byte is still in flight is a no-op on silicon; the
  real "go" for each byte is the IRQ handler's write-back. Timing-sensitive.

## PMU registers [observed]
| Reg | Meaning |
|---|---|
| `0x12` | OOCSTAT: power status, includes a "battery OK" bit |
| `0x18` | bit 0: a boot-mode related flag [unverified meaning] |
| `0x4B` | MBCS1 (charger status) |
| `0x87` | hold switch |

## GPIO [observed]
- Command register `0x3CF00200`: write `port << 16 | pin << 8 | cmd`, cmd `0xE` = drive low,
  `0xF` = drive high. The NOR chip-select is port 0, pin 0.

## NOR flash [device: read-only dump]
- 1 MB on SPI0. Commands: `0x03` read, `0x50`/`0x01` (status write).
- Layout: `0x0` **SysCfg** (`gfCS`: serial, hw id, model, region; **per-device, private**);
  `0x8000` **bootloader** (IMG1, signed + encrypted with the device UID key); image directory at
  `0xFFE00` (`flsh` entries of 0x28 bytes).

## SysInfo block (boot ROM → next stage) [observed]
- At the top of IRAM1: tag `'IsyS'` at `0x2203FF18`, pointer at `0x2203FF1C` to a 0x120-byte block.
- `+0x84` hardware id (`>> 16 == 0x13`), `+0xE0/+0xE4` SDRAM size (`0x04000000`) / base
  (`0x08000000`), `+0xE8/+0xEC` IRAM size/base, `+0xF0/+0xF4` NOR size/base, `+0x98` "MB150".
- Long-running code in IRAM can clobber it.

## Boot chain
1. **Boot ROM** (in the SoC, can't be overwritten): loads and verifies the NOR bootloader, or
   enters **DFU mode** over USB (`05ac:1223`) when forced. DFU is the unbrickable recovery path.
2. **NOR bootloader**: sets clocks, SDRAM timing, power rails, then loads the OS from disk.
3. **OS**: loaded at `0x08000000`.

### Running our own code (tethered DFU, RAM-only) [device]
- An image sent in DFU mode lands at `0x08000000` and execution starts at **`0x08000800`**
  (after a 0x800-byte IMG1 header), **without any cleanup**: MMU, caches and IRQs are left as the
  loader had them, and **the clocks are not set to 216 MHz**.
- Verified: a small stub at `0x08000800` runs on the device (it rebooted the iPod via `SWRCON`).
- So our boot code must mask IRQs, disable MMU/caches and reinitialise them our way, set up
  clocks (from IRAM), and own everything else.
- Recovery when hung: hold switch toggle + Menu+Select for a reset; one hang survived that and
  needed a full battery drain.
