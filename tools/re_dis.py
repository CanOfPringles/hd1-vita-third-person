"""Disassemble Thumb code from a Vita ELF. usage: re_dis.py <elf> <va_hex> <count>"""
import sys
from elftools.elf.elffile import ELFFile
from capstone import Cs, CS_ARCH_ARM, CS_MODE_THUMB

path, va, count = sys.argv[1], int(sys.argv[2], 16), int(sys.argv[3])
data = open(path, "rb").read()
seg = [s for s in ELFFile(open(path, "rb")).iter_segments() if s["p_type"] == "PT_LOAD"][0]
off = seg["p_offset"] + va - seg["p_vaddr"]
md = Cs(CS_ARCH_ARM, CS_MODE_THUMB)
n = 0
for ins in md.disasm(data[off:off + count * 4], va):
    print(f"{ins.address:#x}: {ins.bytes.hex():<10} {ins.mnemonic:<8} {ins.op_str}")
    n += 1
    if n >= count:
        break
