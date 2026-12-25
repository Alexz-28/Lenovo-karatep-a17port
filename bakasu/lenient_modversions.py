#!/usr/bin/env python3
"""Let modules load even if a symbol checksum (modversions CRC) disagrees.

Why: the ROM's vendor modules (display, touch, ...) were built by another compiler
build than ours. The source and config are identical, so the ABI is the same; only the
CRC computation could differ. A mismatch is logged ("disagrees about version of symbol")
and tolerated instead of making the module fail to load.
Usage: lenient_modversions.py <kernel tree>
"""
import sys
p = sys.argv[1] + '/kernel/module/version.c'
s = open(p).read()
old = '''bad_version:
	pr_warn("%s: disagrees about version of symbol %s\\n", info->name, symname);
	return 0;
'''
new = '''bad_version:
	pr_warn("%s: disagrees about version of symbol %s (tolerated)\\n", info->name, symname);
	return 1;
'''
if s.count(old) != 1:
    sys.exit('kernel/module/version.c does not look as expected, not patching')
open(p, 'w').write(s.replace(old, new))
print('patched', p)
