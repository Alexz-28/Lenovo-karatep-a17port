# Handoff notes (keep updated)
- Device: Lenovo K6 Note K53a48 (karatep), bootloader unlocked
- Owner plans to run LineageOS 19.1 (Android 12):
  https://github.com/mohamed4k-1/los19/releases/download/karatep-twrp-47423399788/lineageos-19.1-karatep.zip
- Goal: 4.9 kernel port, then newer Android
- Done: 4.9 kernel compiles (see README). Never booted.
- Now: GitHub Actions for the kernel build; inspecting the 19.1 boot.img
- Next: compare its kernel version and boot header; decide how to make a test boot.img
- Rules: do not call any image safe to flash until it has been tested on the phone
