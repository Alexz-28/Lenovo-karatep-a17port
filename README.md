# Lenovo K6 Note / Plus (karatep): newer Android port

**Status: the 4.9 kernel compiles. It has NOT been booted on a phone. Do not flash it yet.**

Despite the repo name, Android 17 is not working or attempted yet.

## Base
- Kernel: [pranayadmn/android_kernel_lenovo_msm8937-4.9](https://github.com/pranayadmn/android_kernel_lenovo_msm8937-4.9), branch `lineage-17.1`, commit `8d33d0471` (Linux 4.9.232, 2020)
- Config: `karatep-perf_defconfig`
- Fix: `patches/0001` renames two stale device tree labels that stopped the build

## Build
Run `./build.sh`. The output is also in `prebuilt/Image.gz-dtb` (GPL-2.0; source is the commit above plus `patches/`).
The script itself has only been syntax-checked; the same make commands were run by hand.
Compiler warnings were suppressed (`-w`).

## Not done
- No boot.img: it needs a ramdisk and header values from a ROM that matches this kernel
- No device or vendor tree changes
- No hardware testing

## Next steps
1. Back up all stock partitions, especially modem, modemst1/2, fsg and persist.
2. Boot the lineage-17.1 (Android 10) generation first, which this kernel was written for.
3. Collect logs (`/sys/fs/pstore`, `adb logcat`, `dmesg`) and fix display, touch and storage.
4. Then move up: either forward-port karatep to [Mi-Thorium 4.9](https://github.com/Mi-Thorium/kernel_msm-4.9) (has an `a14` branch) or 4.19.
