"""Find code that references given strings in a Vita (ET_SCE_RELEXEC) ELF.

Looks for both literal-pool words and MOVW/MOVT pairs holding the string's
address (segment vaddr based), then prints the containing code.
usage: re_xref.py <elf> <string> [<string>...]
"""
import struct, sys
from elftools.elf.elffile import ELFFile
from capstone import Cs, CS_ARCH_ARM, CS_MODE_THUMB

path = sys.argv[1]
data = open(path, "rb").read()
elf = ELFFile(open(path, "rb"))
segs = [s for s in elf.iter_segments() if s["p_type"] == "PT_LOAD"]
text = segs[0]
tbase, toff, tsz = text["p_vaddr"], text["p_offset"], text["p_filesz"]


def off_to_va(off):
    for s in segs:
        if s["p_offset"] <= off < s["p_offset"] + s["p_filesz"]:
            return s["p_vaddr"] + off - s["p_offset"]


def va_to_off(va):
    for s in segs:
        if s["p_vaddr"] <= va < s["p_vaddr"] + s["p_filesz"]:
            return s["p_offset"] + va - s["p_vaddr"]


def find_all(needle):
    i = data.find(needle)
    while i != -1:
        yield i
        i = data.find(needle, i + 1)


md = Cs(CS_ARCH_ARM, CS_MODE_THUMB)
md.detail = False
text_bytes = data[toff:toff + tsz]


def movw_movt_refs(target):
    lo, hi = target & 0xFFFF, target >> 16
    refs = []
    # scan halfword aligned; decode MOVW (T3) encoding quickly by brute force
    for i in range(0, len(text_bytes) - 8, 2):
        hw1, hw2 = struct.unpack_from("<HH", text_bytes, i)
        if (hw1 & 0xFBF0) == 0xF240 and (hw2 & 0x8000) == 0:  # MOVW
            imm = ((hw1 & 0xF) << 12) | (((hw1 >> 10) & 1) << 11) | (((hw2 >> 12) & 7) << 8) | (hw2 & 0xFF)
            if imm != lo:
                continue
            rd = (hw2 >> 8) & 0xF
            for j in range(i + 4, min(i + 24, len(text_bytes) - 4), 2):
                a, b = struct.unpack_from("<HH", text_bytes, j)
                if (a & 0xFBF0) == 0xF2C0 and (b & 0x8000) == 0 and ((b >> 8) & 0xF) == rd:
                    imm2 = ((a & 0xF) << 12) | (((a >> 10) & 1) << 11) | (((b >> 12) & 7) << 8) | (b & 0xFF)
                    if imm2 == hi:
                        refs.append(tbase + i)
                    break
    return refs


for s in sys.argv[2:]:
    needle = s.encode() + b"\0"
    for off in find_all(needle):
        # must be start of a C string
        if off > 0 and data[off - 1] != 0:
            continue
        va = off_to_va(off)
        print(f"string {s!r} at va {va:#x} (file {off:#x})")
        lit = struct.pack("<I", va)
        lits = [off_to_va(o) for o in find_all(lit) if toff <= o < toff + tsz]
        mm = movw_movt_refs(va)
        print("   literal refs:", [hex(x) for x in lits][:10])
        print("   movw/movt refs:", [hex(x) for x in mm][:10])
