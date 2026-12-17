"""Extract every resource from a Bitsquid v0xF0000004 bundle (HELLDIVERS Vita).

Inflated layout:
  u32 count, 256 bytes properties,
  count * (u64 type, u64 name)  index,
  count * file:
     u64 type, u64 name, u32 variants, u32 stream_offset,
     variants * (u32 lang, u32 size, u32 stream_size),
     then variant data back to back.
Output: <out>/<type>/<name>[.<lang>].bin plus index.tsv
"""
import os, struct, sys

sys.path.insert(0, os.path.dirname(__file__))
from inflate_bundle import inflate

KNOWN = {
    0xA14E8DFA2CD117E2: "lua",
}


def parse(raw):
    (count,) = struct.unpack_from("<I", raw, 0)
    off = 4 + 256
    index = []
    for _ in range(count):
        t, n = struct.unpack_from("<QQ", raw, off)
        index.append((t, n))
        off += 16
    files = []
    for _ in range(count):
        t, n, nv, soff = struct.unpack_from("<QQII", raw, off)
        off += 24
        vh = []
        for _ in range(nv):
            vh.append(struct.unpack_from("<III", raw, off))
            off += 12
        vars_ = []
        for lang, size, ssize in vh:
            vars_.append((lang, raw[off:off + size], ssize))
            off += size
        files.append((t, n, soff, vars_))
    return index, files, off


def main(src, out):
    raw, _ = inflate(src)
    index, files, end = parse(raw)
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, "index.tsv"), "w") as idx:
        for t, n, soff, vars_ in files:
            tname = KNOWN.get(t, f"{t:016x}")
            d = os.path.join(out, tname)
            os.makedirs(d, exist_ok=True)
            for lang, data, ssize in vars_:
                fn = f"{n:016x}" + (f".{lang}" if lang else "") + ".bin"
                with open(os.path.join(d, fn), "wb") as f:
                    f.write(data)
                idx.write(f"{tname}\t{n:016x}\t{lang}\t{len(data)}\t{ssize}\t{soff}\n")
    print(f"{len(files)} files, parsed to {end} of {len(raw)} bytes")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
