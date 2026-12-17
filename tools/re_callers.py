"""List Thumb BL/BLX call sites targeting an address. usage: re_callers.py <elf> <target_hex>"""
import struct, sys
from elftools.elf.elffile import ELFFile

path, target = sys.argv[1], int(sys.argv[2], 16) & ~1
data = open(path, "rb").read()
seg = [s for s in ELFFile(open(path, "rb")).iter_segments() if s["p_type"] == "PT_LOAD"][0]
base, off, size = seg["p_vaddr"], seg["p_offset"], seg["p_filesz"]
code = data[off:off + size]
hits = []
for i in range(0, len(code) - 4, 2):
    h1, h2 = struct.unpack_from("<HH", code, i)
    if (h1 & 0xF800) != 0xF000 or (h2 & 0xC000) != 0xC000:
        continue
    s = (h1 >> 10) & 1
    j1, j2 = (h2 >> 13) & 1, (h2 >> 11) & 1
    i1, i2 = 1 - (j1 ^ s), 1 - (j2 ^ s)
    imm = (s << 24) | (i1 << 23) | (i2 << 22) | ((h1 & 0x3FF) << 12) | ((h2 & 0x7FF) << 1)
    if s:
        imm -= 1 << 25
    pc = base + i + 4
    is_blx = (h2 & 0x1000) == 0
    dest = ((pc & ~3) + imm) if is_blx else (pc + imm)
    if dest == target:
        hits.append(base + i)
print([hex(h) for h in hits])
