#!/usr/bin/env python3
"""Swap the kernel in a header-v0 boot.img, keeping ramdisk and load addresses.
Usage: repack_boot.py original.img Image.gz-dtb output.img"""
import hashlib, struct, sys

src, kern, out = sys.argv[1:4]
d = bytearray(open(src, 'rb').read())
assert d[:8] == b'ANDROID!'
ksize, _, rsize, _, ssize, _, _, page, dt, _ = struct.unpack_from('<10I', d, 8)
assert dt == 0 and ssize == 0, 'unsupported: dt/header version or second stage present'
pad = lambda b: b + bytes(-len(b) % page)
roff = page + len(pad(bytes(ksize)))
ramdisk = bytes(d[roff:roff + rsize])
kernel = open(kern, 'rb').read()

header = d[:page]
struct.pack_into('<I', header, 8, len(kernel))
# the 4.9 kernel only has the configfs USB gadget
assert b'androidboot.usbconfigfs=false' in header
cmd = bytes(header[64:576]).rstrip(b'\0').replace(b'androidboot.usbconfigfs=false', b'androidboot.usbconfigfs=true')
assert len(cmd) < 512
header[64:576] = cmd.ljust(512, b'\0')
sha = hashlib.sha1()
for part in (kernel, ramdisk, b''):
    sha.update(part)
    sha.update(struct.pack('<I', len(part)))
header[576:608] = sha.digest().ljust(32, b'\0')
open(out, 'wb').write(bytes(header) + pad(kernel) + pad(ramdisk))
print('wrote', out)
