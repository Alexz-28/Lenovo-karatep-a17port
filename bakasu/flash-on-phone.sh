#!/system/bin/sh
# Flash a karatep kernel image from the running phone (needs root). No PC.
#   su -c "sh /sdcard/Download/flash-on-phone.sh /sdcard/Download/boot-suki.img"
# Works with the full image (boot-X.img) or the plain one (boot-X-plain-for-lk2nd-fastboot.img).
# It never touches the first 512 KiB of the partition (lk2nd), only what follows it.
# It backs up the current partition first, and checks the written data by reading it back.
set -u
IMG="${1:-}"
LK=524288   # size of the lk2nd part in front of the real boot image
[ -n "$IMG" ] && [ -f "$IMG" ] || { echo "usage: sh flash-on-phone.sh /path/to/boot-image.img"; exit 1; }
[ "$(id -u)" = 0 ] || [ -n "${PART:-}" ] || { echo "run as root (su)"; exit 1; }

# 1. find the boot partition (PART can be set by hand for testing)
if [ -z "${PART:-}" ]; then
  for d in /dev/block/by-name /dev/block/bootdevice/by-name /dev/block/platform/soc/7824900.mmc/by-name; do
    [ -b "$d/boot" ] && PART="$d/boot" && break
  done
fi
[ -n "${PART:-}" ] && [ -e "$PART" ] || { echo "boot partition not found"; exit 1; }
echo "boot partition: $PART"

magic() { dd if="$1" bs=1 skip="$2" count=8 2>/dev/null; }

# 2. current partition must look like lk2nd + android boot image
[ "$(magic "$PART" $LK)" = "ANDROID!" ] || { echo "refusing: the partition has no android boot image after lk2nd (layout differs from what this script knows)"; exit 1; }

# 3. work out which part of the file to write (always the bytes that come after lk2nd)
# (lk2nd is itself packaged as a boot image, so a full image has the magic at 0 AND at $LK)
if [ "$(magic "$IMG" $LK)" = "ANDROID!" ]; then SKIP=$LK                 # full image with lk2nd in front
elif [ "$(magic "$IMG" 0)" = "ANDROID!" ]; then SKIP=0                   # plain image
else echo "refusing: $IMG is not a boot image"; exit 1; fi
FSIZE=$(wc -c < "$IMG")
PLEN=$((FSIZE - SKIP))
PSIZE=$(blockdev --getsize64 "$PART" 2>/dev/null || wc -c < "$PART")
[ "$PLEN" -gt 8000000 ] || { echo "refusing: image too small ($PLEN bytes)"; exit 1; }
[ $((PLEN + LK)) -le "$PSIZE" ] || { echo "refusing: image does not fit the partition"; exit 1; }

# 4. backup (whole partition) before writing anything
OUT="${BACKUP_DIR:-/sdcard/Download}"; mkdir -p "$OUT" 2>/dev/null
BK="$OUT/boot-backup-$(date +%Y%m%d-%H%M%S)-$$.img"
dd if="$PART" of="$BK" bs=1048576 2>/dev/null || { echo "backup failed, nothing written"; exit 1; }
[ "$(wc -c < "$BK")" -eq "$PSIZE" ] || { echo "backup incomplete, nothing written"; exit 1; }
echo "backup saved: $BK"

# 5. write after lk2nd, then verify by reading back
dd if="$IMG" of="$PART" bs=$LK skip=$((SKIP / LK)) seek=1 conv=notrunc,fsync 2>/dev/null || { echo "WRITE FAILED. Restore with: sh $0 $BK"; exit 1; }
sync
A=$(dd if="$IMG" bs=$LK skip=$((SKIP / LK)) 2>/dev/null | head -c "$PLEN" | sha256sum | cut -d' ' -f1)
B=$(dd if="$PART" bs=$LK skip=1 2>/dev/null | head -c "$PLEN" | sha256sum | cut -d' ' -f1)
if [ "$A" = "$B" ]; then echo "OK: written and verified ($PLEN bytes). Reboot to use it."
else echo "VERIFY FAILED. Do NOT reboot. Restore with: sh $0 $BK"; exit 1; fi
echo "To undo: sh $0 $BK"
