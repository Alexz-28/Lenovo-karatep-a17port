#!/usr/bin/env python3
"""Tools for the karatep lk2nd boot image: lk2nd + Android boot image (header v2).

  bootimg.py info    boot.img
  bootimg.py ikconfig boot.img out.config    # kernel config embedded in the kernel (CONFIG_IKCONFIG)
  bootimg.py dtb     boot.img out.dtb        # the dtb inside the image
  bootimg.py strip   boot.img out.img        # the real boot image without the lk2nd part in front (for `fastboot boot`)
  bootimg.py repack  boot.img Image.gz karatep.dtb out.img

The input may be a ROM zip containing boot.img. Everything in front of the real
boot image (the lk2nd part) is copied byte for byte, and so is the ramdisk.
"""
import hashlib, io, re, struct, sys, zipfile, zlib

MAGIC = b'ANDROID!'
HDR = struct.Struct('<8s10I16s512s32s1024sIQIIQ')  # header v2, 1660 bytes


def load(path):
    data = open(path, 'rb').read()
    if data[:2] == b'PK':
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            data = z.read('boot.img')
    return data


def parse_at(data, off):
    if data[off:off + 8] != MAGIC or off + HDR.size > len(data):
        return None
    f = HDR.unpack_from(data, off)
    (_, ksize, kaddr, rsize, raddr, ssize, saddr, taddr, page, ver, osver,
     name, cmd, ident, extra, rdtbo_size, rdtbo_off, hsize, dtb_size, dtb_addr) = f
    if ver != 2 or page not in (2048, 4096, 8192, 16384) or hsize != HDR.size:
        return None
    pg = lambda n: -(-n // page) * page
    end = off + page + pg(ksize) + pg(rsize) + pg(ssize) + pg(rdtbo_size) + pg(dtb_size)
    if end > len(data) + page:
        return None
    return dict(off=off, fields=list(f), page=page, ksize=ksize, rsize=rsize, ssize=ssize,
                rdtbo_size=rdtbo_size, dtb_size=dtb_size, end=end,
                cmdline=(cmd + extra).split(b'\0')[0].decode(errors='replace'))


def find_bootimg(data):
    """Return the real boot image. lk2nd's own image (and its code) also contains
    the magic, so we only accept a valid header v2 whose sizes fit the file."""
    for m in re.finditer(re.escape(MAGIC), data):
        h = parse_at(data, m.start())
        if h:
            return h
    sys.exit('no valid header v2 boot image found in input')


def sections(data, h):
    page, off = h['page'], h['off'] + h['page']
    pg = lambda n: -(-n // page) * page
    out = {}
    for name in ('kernel', 'ramdisk', 'second', 'rdtbo', 'dtb'):
        size = {'kernel': h['ksize'], 'ramdisk': h['rsize'], 'second': h['ssize'],
                'rdtbo': h['rdtbo_size'], 'dtb': h['dtb_size']}[name]
        out[name] = data[off:off + size]
        off += pg(size)
    return out


def gunzip(blob):
    return zlib.decompressobj(31).decompress(blob)


def kernel_blob(kernel):
    return gunzip(kernel) if kernel[:2] == b'\x1f\x8b' else kernel


def release_of(kernel):
    m = re.search(rb'Linux version (\S+)', kernel_blob(kernel))
    return m.group(1).decode() if m else None


def ikconfig(kernel):
    k = kernel_blob(kernel)
    s = k.find(b'IKCFG_ST')
    if s < 0:
        sys.exit('kernel has no embedded config (CONFIG_IKCONFIG missing)')
    return gunzip(k[s + 8:k.find(b'IKCFG_ED', s)])


def cmd_info(path):
    data = load(path)
    h = find_bootimg(data)
    s = sections(data, h)
    print(f"lk2nd prefix bytes: {h['off']}\npage size: {h['page']}")
    print(f"kernel {h['ksize']}  ramdisk {h['rsize']}  dtb {h['dtb_size']}")
    print('cmdline:', h['cmdline'])
    print('kernel release:', release_of(s['kernel']))


def cmd_ikconfig(path, out):
    data = load(path)
    s = sections(data, find_bootimg(data))
    open(out, 'wb').write(ikconfig(s['kernel']))
    print('wrote', out)


def cmd_dtb(path, out):
    data = load(path)
    open(out, 'wb').write(sections(data, find_bootimg(data))['dtb'])
    print('wrote', out)


def cmd_strip(path, out):
    data = load(path)
    h = find_bootimg(data)
    open(out, 'wb').write(data[h['off']:])
    print(f"wrote {out}: dropped {h['off']} bytes of lk2nd")


def cmd_repack(path, kernel_path, dtb_path, out):
    data = load(path)
    h = find_bootimg(data)
    s = sections(data, h)
    s['kernel'] = open(kernel_path, 'rb').read()
    s['dtb'] = open(dtb_path, 'rb').read()
    page = h['page']
    pg = lambda b: b + bytes(-len(b) % page)
    f = h['fields']
    f[1] = len(s['kernel'])       # kernel_size
    f[18] = len(s['dtb'])         # dtb_size
    sha = hashlib.sha1()
    for part in ('kernel', 'ramdisk', 'second', 'rdtbo', 'dtb'):
        sha.update(s[part])
        sha.update(struct.pack('<I', len(s[part])))
    f[13] = sha.digest().ljust(32, b'\0')
    header = HDR.pack(*f)
    image = pg(header) + b''.join(pg(s[p]) for p in ('kernel', 'ramdisk', 'second', 'rdtbo', 'dtb'))
    open(out, 'wb').write(data[:h['off']] + image)
    new = parse_at(open(out, 'rb').read(), h['off'])
    assert new and new['ksize'] == len(s['kernel']) and new['dtb_size'] == len(s['dtb']), 'repack check failed'
    print(f"wrote {out}: {h['off'] + len(image)} bytes, release {release_of(s['kernel'])}")


if __name__ == '__main__':
    cmds = {'info': (cmd_info, 1), 'ikconfig': (cmd_ikconfig, 2), 'dtb': (cmd_dtb, 2), 'strip': (cmd_strip, 2), 'repack': (cmd_repack, 4)}
    if len(sys.argv) < 2 or sys.argv[1] not in cmds or len(sys.argv) != cmds[sys.argv[1]][1] + 2:
        sys.exit(__doc__)
    cmds[sys.argv[1]][0](*sys.argv[2:])
