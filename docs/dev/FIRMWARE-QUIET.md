# RP2350 firmware without the per-chunk debug print (SDC_QUIET)

Status: built 2026-12-16, **not flashed, not tested on the board** (no board in this session). It is the experiment from docs/dev/LOAD-SPEED.md section 3 item 1 / section 5 item 1: does 80 KB/s go up when the 64-byte chunk handler stops printing one UART line per chunk?

## 1. What changed

Base: stock MiSTle-Dev/FPGA-Companion at commit **47ca358** (2026-12-01, "Enable delayed FPGA cold boot for Mini20k"), the same commit the PCEHero RP2350 firmware was built on (PCEHero_RP2350_firmware_source/README.md). Board: `cmake -DBOARD=PICO2` (MISTLE_BOARD=1, PICO_BOARD pico2_w, RP2350 Arm secure), which is the build for the Icepi Zero on the MiSTle carrier (PCEHero/docs/BOARD-DAY.md section 8). The CD-ROM drive of the PCEHero firmware is NOT in this build; nothing of PCEHero is used.

Two edits, nothing else:

- `src/sdc.c`, `image_send_chunk()` (line 525 at this commit; it was line 409 in the older checkout described in LOAD-SPEED.md): the line `sdc_debugf("IMG %d: sending %lu of %lu", ...)` is now inside `#if !defined(SDC_QUIET) || !SDC_QUIET`.
- `src/rp2040/CMakeLists.txt`: cache option `SDC_QUIET` (default 0, so the normal build is unchanged); `-DSDC_QUIET=1` defines `SDC_QUIET=1` for the target.

I read the rest of the image path (`sdc_handle_event`, `sdc_rom_image_get_buffer`, `image_send_chunk`): that was the only print per chunk. The other prints there are one-time ("no image to send", "no data requested", "download done, closing file", "selected/deselected") or only on errors ("spourious interrupt", "core request timeout"). `DRV %d: lba ...` is per sector but only for drive reads (floppy/HDD style), not for the `.cps1` image. Prints elsewhere in the IRQ path: none per chunk (`sys_handle_interrupts` has its debugf commented out). The UART itself is still on; only that line is gone.

The diff (also in `/tmp/ext2tmp/cps1-out/fpga-companion-quiet.patch`, a scratch copy, not in git):

```diff
diff --git a/src/rp2040/CMakeLists.txt b/src/rp2040/CMakeLists.txt
index 05239c4..0db708a 100644
--- a/src/rp2040/CMakeLists.txt
+++ b/src/rp2040/CMakeLists.txt
@@ -101,6 +101,12 @@ add_executable(${PROJECT}
 
 family_add_pico_pio_usb(${PROJECT})
 
+# cmake -DSDC_QUIET=1: leave out the per-chunk "IMG n: sending ..." debug line in sdc.c image_send_chunk (faster image load)
+set(SDC_QUIET 0 CACHE STRING "1 = no per-chunk UART debug print in the image loader")
+if(SDC_QUIET)
+   target_compile_definitions(${PROJECT} PRIVATE SDC_QUIET=1)
+endif()
+
 # regenerate version.h from git on every build
 add_custom_target(version_h
     COMMAND ${CMAKE_COMMAND} -DVERSION_H=${CMAKE_CURRENT_BINARY_DIR}/version.h
diff --git a/src/sdc.c b/src/sdc.c
index 9ba30de..3f34542 100644
--- a/src/sdc.c
+++ b/src/sdc.c
@@ -522,7 +522,11 @@ static void image_send_chunk(int image, uint32_t len) {
   // don't send more bytes then left in file
   if(len > image_bytes2send[image]) len = image_bytes2send[image];
 
+#if !defined(SDC_QUIET) || !SDC_QUIET
+  // one UART line per image chunk (64 bytes on the CPS1 core) costs about 0.5 ms at
+  // 921600 baud. Build with cmake -DSDC_QUIET=1 to leave it out.
   sdc_debugf("IMG %d: sending %lu of %lu", image, len, image_bytes2send[image]);
+#endif
 
   // read data from image file
   unsigned char buffer[len];
```

## 2. Build steps (exact)

Paths with a space in them (`/Volumes/External II`) are risky in cmake; the work folder is reached through the symlink `/tmp/ext2tmp` (-> `/Volumes/External II/tmp`), so the build paths have no space. Work folder: `/Volumes/External II/tmp/cps1-fw`.

1. Source: `git clone https://github.com/MiSTle-Dev/FPGA-Companion fc-up && cd fc-up && git checkout -b cps1-quiet 47ca358 && git submodule update --init --recursive`, then apply the diff above (`git apply fpga-companion-quiet.patch`).
2. SDK: pico-sdk 2.2.0 from `/Volumes/External II/tools/pico-sdk` is **not enough**. FPGA-Companion at this commit stops with `#error "Please update your TinyUSB installation!"` (needs TinyUSB >= 0.20.0, the SDK carries 0.18.0). Not changed in `tools/pico-sdk`: a copy was made, `rsync -a --exclude .git tools/pico-sdk/ pico-sdk-tusb20/`, with `lib/tinyusb` replaced by `git clone --depth 1 --branch 0.20.0 https://github.com/hathach/tinyusb` and the `Pico-PIO-USB` folder copied from the old `lib/tinyusb/hw/mcu/raspberry_pi/` (the SDK's tinyusb 0.20.0 clone does not include that submodule).
3. Toolchain: `/Volumes/External II/tools/arm-gnu-toolchain-14.2.rel1-darwin-arm64-arm-none-eabi` (GCC 14.2.1), symlinked as `arm-gcc` in the work folder.
4. Build:
```
export PICO_SDK_PATH=/tmp/ext2tmp/cps1-fw/pico-sdk-tusb20
export PICO_TOOLCHAIN_PATH=/tmp/ext2tmp/cps1-fw/arm-gcc
export PATH=$PICO_TOOLCHAIN_PATH/bin:$PATH TMPDIR=/tmp/ext2tmp
mkdir build-quiet && cd build-quiet
cmake -DBOARD=PICO2 -DSDC_QUIET=1 ../fc-up/src/rp2040
make -j8
```
   `picotool` is not needed for the build (the SDK uses the installed `/opt/homebrew/bin/picotool` only for the UF2/metadata step; it worked). A second build with `-DSDC_QUIET=0` (reference, same tree) was made for the comparison below.
5. Result: `build-quiet/fpga_companion.uf2`, copied to **`/Volumes/External II/tmp/cps1-out/rp2350_companion_quiet.uf2`** (1,715,712 bytes, sha256 `051a42d9e5738658efd8551667b094194b3984ad7d5b9e534eccc63b84e64760`). NOT in git.

Note on the older checkout `tools/FPGA-Companion` (HEAD 435bab8, 2026-08-07): it does not build for PICO2 as it stands (CMakeLists lists `../freertos_callbacks.c`, but the file is in `rp2040/`; `mcu_hw_jtag_is_active` is not declared for MISTLE_BOARD 1). That is why 47ca358 was used.

## 3. What was tested without a board

- cmake and make finish without errors for both SDC_QUIET=1 and SDC_QUIET=0.
- Warnings: 25 in both builds, identical count, all in upstream code (btstack, FreeRTOS, mcu_hw, menu.c, tusb_asix, tusb_xinput, at_wifi, mcu_hw_network). **None in sdc.c.** So "no warnings" is not true for the whole firmware; the change adds none.
- `picotool info`: family ID `rp2350-arm-s`, target chip RP2350, image type ARM Secure, pico_board `pico2_w`, SDK 2.2.0, binary 0x10000000 to 0x100d157c. UF2 header family `0xe48bff57` (RP2350 Arm secure), the same as `PCEHero-Beta/fpga_companion_pcehero_rp2350.uf2` (1,867,264 bytes, with the CD drive) and `68KHero-testdata/release/fpga_companion_standard_rp2350.uf2` (1,527,808 bytes). Size is plausible: between the two.
- Quiet vs reference build: UF2 same size (1,715,712); ELF `text` 861,560 vs 861,624 bytes (64 bytes less); `strings` finds `sending %lu` in the reference ELF and not in the quiet one. The difference is only that print (plus the build timestamp).

## 4. NOT tested

Flashing, boot, USB pads, the OSD menu, SD loading, the load speed (the whole point). Whether the print is really the 0.5 ms is the open experiment; expected about 200 KB/s (est., LOAD-SPEED.md). Which firmware is on the board now is not known to me: PCEHero's notes say the PCEHero (CD) firmware was flashed on 2026-12-08, and the plain PICO2 build before that. Flashing this UF2 removes the PCEHero CD drive until that UF2 (`PCEHero-Beta/fpga_companion_pcehero_rp2350.uf2`) is flashed back; CPS1 does not use the CD.

## 5. How to flash (from the Icepi/MiSTle carrier docs; the owner has done this before, I have not)

Source: PCEHero/docs/BOARD-DAY.md section 8, read from MiSTle-Dev/Boards `icepi_carrier` (2026-12-04), marked there as not tried by the agent.

- The Icepi Zero must sit on the carrier (the RP2350 gets its 3.3 V from the Icepi and does not run without it).
- Carrier USB-C **J2** is the RP2350's own USB; **SW1 "Boot"** is the BOOTSEL button.
- Hold SW1, plug the Mac into J2 with a data cable (or, if already connected, press reset/replug while holding SW1), release: a drive **RP2350** (volume name RP2350, an `INFO_UF2.TXT` and `INDEX.HTM` inside) appears on the Mac.
- Copy `/Volumes/External II/tmp/cps1-out/rp2350_companion_quiet.uf2` onto that drive (Finder drag-and-drop or `cp`). The drive disappears and the board restarts by itself. Alternative: `picotool load -x rp2350_companion_quiet.uf2` with the board in BOOTSEL (not tried; `picotool` is at `/opt/homebrew/bin/picotool`).
- After the restart the FPGA bitstream is unaffected (the RP2350 flash is separate from the FPGA configuration), so the OSD/SD should come up as before. Load a `.cps1` and time it with the poller (`/tmp/ext2tmp/cps1_loadpoll.sh`): 80 KB/s before; if it stays 80 KB/s the print was not the cost (next: LOAD-SPEED.md section 5 item 2, GPIO toggles per phase).
- Uncertain: I do not know whether SW1 sits on this carrier revision exactly as the README says; if the drive does not appear, check J2 vs the Icepi's own USB and the cable.
