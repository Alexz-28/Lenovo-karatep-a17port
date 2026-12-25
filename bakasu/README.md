# karatep mainline kernel + BakaSU (root)

GitHub Actions builds the mainline 7.1.x kernel from
[mohamed4k-1/linux](https://github.com/mohamed4k-1/linux) (`msm89x7/7.1.3`) with
[BakaSU](https://github.com/Baka-SU/BakaSU) built in (tracepoint hook, no source edits).

## Run
Actions -> "Build karatep mainline kernel with BakaSU" -> Run workflow.

- `rom_url` empty: compile test only. The config is rebuilt from the device tree's fragments, so it may not match your ROM.
- `rom_url` = link to the boot.img (or the ROM zip) of the Android 17 build that boots on your phone:
  the config is read back out of that kernel (CONFIG_IKCONFIG), so the new kernel matches it and the ROM's modules still load.
  Alternative to a link: commit the file as `bakasu/inputs/boot.img`.

Artifact `karatep-bakasu` (also published as a pre-release named `build-N`):
- `boot-control-noroot.img`: same kernel as your ROM, **no root**. Flash this first: if it fails, the problem is not BakaSU.
- `boot-bakasu.img`: ROM boot.img with the kernel and dtb swapped (lk2nd and ramdisk byte-identical). For `fastboot flash boot`.
- `boot-bakasu-plain-for-fastboot-boot.img`: the same without the lk2nd part in front. For a RAM test with `fastboot boot`.
- `karatep-bakasu-flash.zip`: recovery zip that writes that image to `boot`
- `stock-boot.img`: your original, for going back
- `Image.gz`, `*.dtb`, `.config`, `SHA256SUMS`

## Why not AnyKernel3
The boot partition holds lk2nd followed by the real Android boot image. AnyKernel3 would
read the lk2nd part as the boot image and replace lk2nd's code with the Linux kernel.
`bootimg.py` finds the real image after lk2nd and replaces only its kernel and dtb.

## Using it
1. `fastboot boot boot-bakasu-plain-for-fastboot-boot.img` first, to test it from RAM (if your lk2nd allows it).
2. Install the BakaSU manager app (or the official KernelSU manager; BakaSU supports both).
3. Go back: `fastboot flash boot stock-boot.img`.

Untested on hardware. Status of the last run is in `NOTES.md`.
