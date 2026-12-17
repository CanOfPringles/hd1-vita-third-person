"""Inflate a Bitsquid (v0xF0000004) bundle into its raw decompressed payload.

Layout: u32 version, u32 uncompressed_size, u32 padding, then chunks of
(u32 compressed_len, zlib data) each inflating to <= 64 KiB.
"""
import struct, sys, zlib


def inflate(path):
    with open(path, "rb") as f:
        data = f.read()
    ver, usize, _pad = struct.unpack_from("<III", data, 0)
    if ver != 0xF0000004:
        raise ValueError(f"unexpected version {ver:#x}")
    off, out = 12, bytearray()
    while off < len(data) and len(out) < usize:
        (clen,) = struct.unpack_from("<I", data, off)
        off += 4
        chunk = data[off:off + clen]
        off += clen
        if clen == 0x10000:  # stored uncompressed
            out += chunk
        else:
            out += zlib.decompress(chunk)
    return bytes(out[:usize]), usize


if __name__ == "__main__":
    src, dst = sys.argv[1], sys.argv[2]
    raw, usize = inflate(src)
    with open(dst, "wb") as f:
        f.write(raw)
    print(f"{src}: {len(raw)} bytes (header says {usize})")
