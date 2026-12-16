#!/usr/bin/env python3
"""Replace the appended DTB in a WR1300 v3 LZMA uImage (normal or recovery).
Recovery also needs the NAND sysupgrade hook inside its built-in initramfs.
Run from ImageBuilder, with the original DTB saved before applying the overlay.
"""
import argparse
import lzma
from pathlib import Path
import struct
import subprocess
import tempfile
import zlib

HOOK = Path(__file__).resolve().parents[1] / 'files/cudy-wr1300s-128mb-nand/lib/upgrade/platform.sh'


def replace_hook(cpio):
    # Keep newc offsets intact by padding the shorter script with newlines.
    pos = 0
    while cpio[pos:pos+6] == b'070701':
        size = int(cpio[pos+54:pos+62], 16)
        start = pos + 110
        end = start + int(cpio[pos+94:pos+102], 16)
        data = (end + 3) & ~3
        if cpio[start:end] == b'lib/upgrade/platform.sh\0':
            hook = HOOK.read_bytes()
            if len(hook) > size:
                raise ValueError('NAND upgrade hook too large')
            return cpio[:data] + hook.ljust(size, b'\n') + cpio[data+size:]
        pos = (data + size + 3) & ~3
    raise ValueError('no platform.sh in initramfs')


def recovery(kernel):
    # Linux embeds a separate LZMA stream (lc1/lp2/pb2, unknown size).
    start = kernel.index(bytes.fromhex('6d00001000') + b'\xff' * 8)
    decoder = lzma.LZMADecompressor(format=lzma.FORMAT_ALONE)
    cpio = replace_hook(decoder.decompress(kernel[start:]))
    room = len(kernel) - start - len(decoder.unused_data)
    filters = [dict(id=lzma.FILTER_LZMA1, lc=1, lp=2, pb=2, preset=9)]
    stream = lzma.compress(cpio, format=lzma.FORMAT_ALONE, filters=filters)
    if len(stream) > room:
        raise ValueError('initramfs no longer fits')
    return kernel[:start] + stream.ljust(room, b'\0') + decoder.unused_data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--recovery', action='store_true')
    args = parser.parse_args()
    image = args.source.read_bytes()
    header = bytearray(image[:64])
    if header[:4] != bytes.fromhex('27051956') or header[28:32] != bytes([5, 5, 2, 3]):
        raise ValueError('expected a Linux MIPS LZMA kernel')
    raw = lzma.decompress(image[64:], format=lzma.FORMAT_ALONE)
    stock = Path('original.dtb').read_bytes()
    if not raw.endswith(stock):
        raise ValueError('unexpected upstream DTB')
    kernel = raw[:-len(stock)]
    if args.recovery:
        kernel = recovery(kernel)
    with tempfile.TemporaryDirectory() as tmp:
        src, dst = Path(tmp)/'kernel', Path(tmp)/'kernel.lzma'
        src.write_bytes(kernel + Path('patched.dtb').read_bytes())
        subprocess.run(['staging_dir/host/bin/lzma', 'e', src, '-lc1', '-lp2', '-pb2', dst], check=True)
        payload = dst.read_bytes()
    if not args.recovery and 64 + len(payload) > 0x600000:
        raise ValueError('kernel exceeds NAND partition')
    # Preserve the release timestamp, load address and entry point.
    struct.pack_into('>I', header, 12, len(payload))
    struct.pack_into('>I', header, 24, zlib.crc32(payload))
    struct.pack_into('>I', header, 4, 0)
    struct.pack_into('>I', header, 4, zlib.crc32(header))
    args.output.write_bytes(header + payload)


if __name__ == '__main__':
    main()
