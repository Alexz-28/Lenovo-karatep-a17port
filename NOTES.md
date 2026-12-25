# Handoff notes (keep updated)
- Device: Lenovo K6 Note K53a48 (karatep), bootloader unlocked
- Owner plans to run LineageOS 19.1 (Android 12):
  https://github.com/mohamed4k-1/los19/releases/download/karatep-twrp-47423399788/lineageos-19.1-karatep.zip
- Goal: 4.9 kernel port, then newer Android
- Done: 4.9 kernel compiles (see README). Never booted.
- 19.1 boot.img: kernel 3.18.124, Android 12, header v0, page 2048
- Actions "Build karatep 4.9 kernel" artifact holds: kernel, UNTESTED-test-boot.img, restore-boot-los19.img (artifacts expire after 90 days)
- 4.9 config has no PSTORE, so no crash logs survive a reboot. Consider adding ramoops.
- Test only with `fastboot boot UNTESTED-test-boot.img` (RAM only). Never `fastboot flash` it.
- Likely problems: ROM's vendor files and init scripts were made for 3.18
- Rules: do not call any image safe to flash until it has been tested on the phone

## Paused 2026-12-06 02:10: phone does not boot
- Symptom: goes to TWRP, runs OpenRecoveryScript (~10 s), reboots, repeats. Fastboot works.
- /data failed to mount ("Invalid argument") already before any erase. Cause unknown.
- Done from fastboot: erased cache, userdata, misc. `fastboot format userdata` fails on the PC (apparently missing mke2fs.exe).
- Suggested flashing LOS 19.1 from fastboot: boot.img->boot, vendor.raw->preload, system.raw->system. Per-step OKAY results were not confirmed. Still loops.
- userdata is blank, so mount errors for /data are expected now.
- No report that the 4.9 test image was ever run.

### Resume here
1. Get full platform-tools (with mke2fs.exe), then `fastboot format:ext4 userdata`, `fastboot erase misc`, `fastboot reboot`.
2. If still looping, collect read-only logs during TWRP:
   `adb wait-for-recovery`, then `adb shell dmesg`, `adb shell cat /tmp/recovery.log`
3. Check dmesg for mmc errors before concluding anything about the eMMC.
4. Try a fresh TWRP and a known ROM.
5. Only after a ROM boots normally, return to the 4.9 kernel test.

## 2026-12-24: Android 17 mainline boots; BakaSU build
- The phone now runs LineageOS 24.0 (Android 17) on a mainline 7.1.3 kernel by mohamed4k-1 (booted through lk2nd).
  Device tree: https://github.com/mohamed4k-1/android_device_lenovo_karatep_mainline
- The 4.9 kernel in this repo is obsolete.
- BakaSU (KernelSU fork) compiles on 7.1.3 in tracepoint mode, without edits; it needs CONFIG_KALLSYMS_ALL=y.
- The kernel has MODVERSIONS off, so ROM modules load if the release string is exactly `7.1.3-msm89x7`.
  Build with `LOCALVERSION=` set (empty) or git adds a "+".
- Workflow: .github/workflows/bakasu-kernel.yml, tools in bakasu/.
- Run 51665900153 (compile test, no ROM image): OK, about 30 min. Release `7.1.3-msm89x7`, 458 ksu symbols in vmlinux.
  The config in this run was reconstructed from the device fragments (it turns on MODVERSIONS and RUST). It is not verified against the ROM.
- Next: run the workflow with `rom_url` set to the working Android 17 boot.img (or its zip). That reads the config from the ROM kernel
  and produces boot-bakasu.img + flash zip. Check the "config differences" and "kernel release" lines in the log first.
- Not tested on the phone.
- 2026-12-25: first ROM-config build had silently lost CONFIG_RUST (no bindgen on the runner) and used a newer kernel commit than the ROM.
  Fixed: ROM kernel = commit c177d1200 (its dtb is byte-identical), clang 22.1.8, rustc 1.93.1, bindgen 0.72.1 (0.72.0 left struct fields out with libclang 22).
  Run 51691528198: OK. Rust on, same release, same dtb, 461 ksu symbols. boot-bakasu.img sha256 7d77f884...
- Remaining risk: module symbol versions (MODVERSIONS=y) built with clang 22.1.8 instead of the ROM's AOSP 22.0.2.
  If display or touch are missing after boot, check `dmesg | grep -i -E 'disagrees|version magic|Unknown symbol'`.

## 2026-12-25 night: unattended session
- GitHub refuses to start ANY job ("recent account payments have failed or your spending limit needs to be increased"). Fix: GitHub Settings -> Billing & plans. Nothing below has been built.
- Last good build: run 51691528198 (artifact karatep-bakasu, 30 days). Not tested on a phone.
- Why modules matter: display (DRM_MSM) and touch are modules on the ROM's /vendor (EROFS in the `preload` partition). Storage and filesystems are built in.
  So if a CRC/BTF difference blocks module loading, the phone boots to a black screen. Fixes added (unbuilt):
  bakasu/lenient_modversions.py (tolerate "disagrees about version of symbol"), CONFIG_MODULE_ALLOW_BTF_MISMATCH=y (bakasu/common.config).
- Workflow now also builds a control image without root (boot-control-noroot.img) and publishes a release build-N.
- Test order: control image first, then boot-bakasu.img. If the control image fails the problem is not BakaSU.
- No Rust modules in the ROM config (Rust is built in), so rustc differences do not matter for module loading.
