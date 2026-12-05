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
