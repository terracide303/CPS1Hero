# Why the OSD opens late after a power-up (71 s), and fast afterwards

Status 2026-12-16: analysis only (log + firmware source + RTL read). No board, no build, nothing flashed. Cause 1 is proven from the log, cause 2 (the firmware mechanism) is a well-founded suspicion; section 5 has the cheapest check.

Working example looked at: `PCEHero-Beta/README.md:92-95` (Select+Start opens the menu; the HuCard is picked as a drive, so it loads through the direct route and the firmware is never saturated), `cps1-ecp5-45f/docs/dev/notes/LOAD-SPEED-AMIGA.md:17` (MiniMig loads Kickstart through a 512-byte image FIFO, 8 times fewer IRQs per byte than our 64-byte one), `/tmp/ext2tmp/cps1_loadpoll_b6.log` (the same beta6 bitstream loading 3wonders.cps1 in 2.5 s through drive 0 at 15:46-15:47), and the stock firmware at commit 47ca358 (`main.c`, `menu.c`, `hid.c`, `sysctrl.c`, `sdc.c`, `rp2040/mcu_hw.c`).

## 1. The measurement (`/tmp/ext2tmp/cps1_bootpoll.log`, probe.py cps1, ~1 line/s)

| time | since core start | what the probe says |
|---|---|---|
| 15:49:10 | 0 s | frame counter w9 = 0x0d, all counters 0 |
| 15:49:11 | 1 s | n_hid = 12 bytes (c_hid 5), n_osd = 2 (c_osd 1): the firmware is alive. w11 = 0xbdd2c: **loading = 1, ioctl_downl = 1, dwnld_busy = 1, hold_rst = 1, spi_irqn = 1 (no IRQ pending)** |
| 15:49:26 | 16 s | n_hid starts to grow (0x30, 0x5a ... 0x10e): this is when Dennis started pressing the pad (confirmed by him), not a late USB start |
| 15:49:11 .. 15:50:19 | 1 .. 69 s | w11 keeps `loading = 1, ioctl_downl = 1, hold_rst = 1` in every sample. **n_osd stays at 2, osd_enable_events at 0 for the whole time, although n_hid shows pad events arriving** |
| 15:50:20 | 70 s | w11 = 0x8de24: `loading = 0, loaded = 1, ioctl_downl = 0, dwnld_busy = 0`. In the same second osd_enable_events 0 -> 1 and n_osd 2 -> 0x824 (the menu is drawn) |

So the menu opens in the very second in which the game download ends. Dennis's presses during the 54 s before were not lost: the firmware only acted on them once the load was over.

Two further numbers fit this exactly:

* w50 `ms_hid_to_osd` = 0x1188 = 4488 ms. The FPGA counter `ms_cnt` is 16 bit (wraps at 65536 ms) and starts at the first HID byte (about 1 s after start): 70.0 s - 65.5 s = about 4.5 s. The real latency is therefore about 70 s, not 4.5 s.
* The load time itself: `3wonders.cps1` (the largest game, 5,570,688 bytes) at the old route's 80 KB/s = 69.6 s. The same file loaded earlier on this board through the slow route took 65 s (`cps1_loadpoll_b6.log`, 15:44:59 to 15:46:05, `w51..w54 = 0`, w6 growing by about 85 KB/s). Through drive 0 with the start sector (SDC cmd 6) the same file takes 2.5 s (same log, `w53 = 0x09d5818b`: 0x09d5 = 2517 ms, flags 0x8b = mount, cmd 6, done).

Conclusion: at power-up the game is **not** loaded through the fast direct route but through the old image route (the 80 KB/s FIFO route) and that takes 70 s.

## 2. Why the slow route runs at power-up (cause 1, proven by the numbers, source of the trigger not read from the card)

`main.c:86` runs `sdc_mount_defaults()` before the main loop. It mounts every `driveN=` and `imageN=` line of `cps1.ini` on the SD card (the firmware ignores the `default=` attributes of the XML). The `image1=/sd/game.cps1` line is what starts the slow route (SDC cmd 8, 64-byte FIFO); a `drive0=` line would use SDC cmd 4 + 6 (direct).

An `image1=` line is on the card because **all documentation and every earlier beta wrote it**: `docs/CONVERTING.md:24` ("the repo has one; it says `image1=/sd/game.cps1`; the OSD can write it for you"), `docs/dev/STATUS.md:55` (Save settings writes `image1=...`), and the beta5 Save button wrote it too. `docs/dev/DIRECTLOAD.md` section 3 and README line 19/23 warn to remove it, but the card of the test board was not changed (it cannot be read from here: no card in the reader, and the board has no read-back of the ini). The FPGA cannot tell the route apart in w11 alone; w53 bit 0 (mount seen, SDC cmd 4) and w6 growth would (section 5).

Why it is quick afterwards: a game picked from the OSD goes through `Game (.cps1)` = drive 0 = direct route (about 2.5 s), the firmware is idle while it loads, and the menu works. Only the automatic power-up load uses the slow route.

## 3. Why the menu waits for the load (cause 2, firmware mechanism, suspected)

Pad and keyboard input is not the problem. `hid.c` and `rp2040/usb_hid.c` push the reports from the USB task straight over SPI (that is why n_hid grows during the load). What waits is the **menu task**:

* The menu opens in `menu_task` (`menu.c:1950-2023`, `menu_do(MENU_EVENT_TOGGLE)` -> `osd_enable()`, `menu.c:1819-1822`, `osd_u8g2.c:93-104`). Every key, button and gamepad toggle only does `menu_notify()` = a queue post (`menu.c:2079-2084`). The Select+Start path of this core is the FPGA's virtual button press (`cps1_ecp5_top.sv:73-82`, `osd_btn`) -> SYS IRQ -> `sys_handle_event()` -> `menu_button_state()` -> `menu_notify(MENU_EVENT_TOGGLE)` (`sysctrl.c:295`, `menu.c:2142-2147`).
* Priorities (stock source): `com_task` (FPGA communication, handles every SDC IRQ and sends the image chunks) = `CONFIG_MAX_PRIORITY - 1` = **31** (`main.c:140`); `menu_task` = `configMAX_PRIORITIES - 3` = **29** (`menu.c:2068`); `usb_task` = 32, clamped by FreeRTOS to 31 (`rp2040/mcu_hw.c:602`, `configMAX_PRIORITIES` is 32). So the USB task shares the top priority with `com_task` (time slicing is on, `FreeRTOSConfig.h:68`) and **the menu task is below both**.
* The slow image route is one IRQ round trip per 64-byte chunk: `sdc_handle_event()` -> `image_send_chunk()` (`sdc.c:525-560`: file lock, `f_read` of 64 bytes, **one UART debug line**, an SPI write). From `LOAD-SPEED.md` the handler is the bottleneck: one cycle is about 800 us and the FPGA loader is idle 94% of that; the firmware is therefore about 94% busy in a priority-31 task for the whole 70 s. The menu task at priority 29 only runs in the short gaps, and when it gets there its SPI access (`mcu_hw_spi_begin()`, a mutex, `rp2040/mcu_hw.c:183,237`) competes with the chunk SPI writes, which re-take the mutex as soon as they release it.
* This matches the log: not even the first OSD byte (the enable command, n_osd +3) arrives for 69 s, then everything (n_osd +0x822) arrives at once when the IRQ stream stops.

This is the part that was not proven (no UART log of the firmware and no priority trace); the cost-free test is in section 5. The load duration (cause 1) alone already explains the timing of the whole log.

## 4. What was ruled out

* **USB/HID enumeration is not late.** n_hid = 12 bytes at +1 s are the firmware's own first HID reads (`main.c:70-75`, DB9 state and keyboard LEDs); a gamepad only sends a report when a button changes, so n_hid only rises when somebody presses. The step at +16 s is the first press.
* **No XML / ini wait.** `inifile_config_read()`, `config.xml` search and the XML-from-core parse (`main.c:28-60`) finish within the first second (n_osd = 2 at +1 s, `osd_init()` has run). The "wait 200 x 10 ms for the SD" delay seen on the MSXHero is not in this path.
* **The FPGA does not block the toggle.** `hid_cps1.v` only produces `menu_combo`, the top turns it into a 100 ms button pulse (`cps1_ecp5_top.sv:75-82`) and `sysctrl_cps1.v` (`:36-81`, `:108-113`) raises the SYS IRQ on any change of the two button bits; nothing there looks at `loading`, `hold_rst` or `dwnld_busy`. `spi_irqn = 1` in the samples shows no IRQ was stuck pending.
* **The direct-mode loader keeps no SPI busy**: it reads the card itself (`cps1_sd_direct.sv`); the firmware only sends cmd 4 + cmd 6 once.
* The `ready` action (`cps1.xml`, `R = 0`, releases the core reset) is skipped while an image upload is running (`main.c:92-100`, "Image upload in progress, delaying ready action"). That is the reason `hold_rst` stays 1 during the load; it is not a menu gate.

## 5. Cheapest further measurements

1. **Same bootpoll, plus the load words** (no build): add `w6, w20, w51, w52, w53, w54` (read them like `cps1_loadpoll.sh` does with `cps1_read60.py`, since `probes/cps1.json` has no map for w51..w54 yet). Expected if this analysis is right: `w6` grows by about 80 KB/s from +1 s to +70 s, `w53` bit 0 = 0 (no drive-0 mount), `w51 = 0`. If instead `w53 & 3 = 3` and `w51` grows, the power-up load is direct and cause 1 is wrong.
2. **Control experiment** (no build, 1 minute, the card in a reader): delete the `image1=` line of `cps1.ini` on the SD card (or rename the file), power-cycle, run the bootpoll. Expected: `loading` drops to 0 after 0 to 3 s and `osd_enable_events` becomes 1 within a few seconds of the first press. This decides it.
3. Optional, to prove the firmware mechanism: during a slow load read `n_osd` (w37..w50 map: `n_osd`) while pressing the menu button every 5 s; with `SDC_QUIET=1` firmware (`docs/dev/FIRMWARE-QUIET.md`, the UF2 exists: `/Volumes/External II/tmp/cps1-out/rp2350_companion_quiet.uf2`) the gaps for the menu task get about twice as long, so the menu should open sooner during the same load.

## 6. Fix proposal, cheapest first

| # | Fix | Needs a build? | Effect |
|---|---|---|---|
| 1 | Replace the `image1=` line of the SD card's `cps1.ini` by `drive0=/sd/game.cps1` (the repo's `examples/cps1.ini` already has it; it was in the repo root when this note was written), or delete the line. The OSD's Save writes the drive line on the beta6+ menu. | No (SD card only) | Power-up load 2.5 s (contiguous file; `check_contiguous.py`), the menu is usable a few seconds after the power-up. Stops the firmware saturation completely. |
| 2 | Docs: `docs/CONVERTING.md:24` and `docs/dev/STATUS.md:55` still say `image1=`; change them to `drive0=` (done 2026-12-16 after the merge of `directload` into `main`). | No (docs) | Prevents the trap for the next user. |
| 3 | Keep the slow route usable at power-up: set `IMAGE_FIFO_BITS = 9` (512-byte FIFO as MiniMig, `LOAD-SPEED-AMIGA.md:17`) in `cps1_sdload`. 8 times fewer IRQs per byte, so the firmware idles between chunks and the menu task runs. | **Bitstream** (parameter, about 20 to 30 min build + nextpnr seeds) | Slow-route load faster and the menu no longer starved. Only worth it if the slow route must stay a supported power-up path. |
| 4 | Firmware: give the menu task at least the priority of `com_task` (`menu.c:2068`: `configMAX_PRIORITIES - 1`) so time slicing shares the CPU, or `taskYIELD()`/`vTaskDelay(1)` after every 16th chunk in `image_send_chunk()`; plus `SDC_QUIET=1`. | **Firmware** (RP2350 UF2) | The menu opens during any image upload. It changes stock behaviour for all MiSTle cores, so it would have to go upstream or be kept as a patch like `FIRMWARE-QUIET.md`. Do only if 1 to 3 are not enough. |

Recommended order: 1 now (one line in a text file, decides the question together with measurement 2), then 2; 3 and 4 only if somebody wants the slow route at power-up.
