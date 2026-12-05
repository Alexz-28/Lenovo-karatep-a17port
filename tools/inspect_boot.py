#!/usr/bin/env python3
"""Print the header and kernel version of an Android boot.img (header v0-v2)."""
import re, struct, sys, zlib

data = open(sys.argv[1], 'rb').read()
assert data[:8] == b'ANDROID!', 'not an Android boot image'
f = struct.unpack('<10I', data[8:48])
names = ('kernel_size kernel_addr ramdisk_size ramdisk_addr second_size second_addr '
         'tags_addr page_size header_version_or_dt_size os_version').split()
for n, v in zip(names, f):
    print(f'{n}: {v:#x}')
print('cmdline:', (data[64:576] + data[608:1632]).replace(b'\0', b'').decode(errors='replace'))
page = f[7]
kernel = data[page:page + f[0]]
if kernel[:2] == b'\x1f\x8b':
    kernel = zlib.decompressobj(31).decompress(kernel)
m = re.search(rb'Linux version \d[^\n\0]*', kernel)
print(m.group().decode(errors='replace') if m else 'kernel version string not found')
