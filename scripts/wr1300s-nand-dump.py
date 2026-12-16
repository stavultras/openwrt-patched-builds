#!/usr/bin/env python3
"""Build a data-only 128 MiB MT7621 parallel NAND image for a WR1300S.
Use your own 64 KiB factory and bdinfo backups from stock NOR. The programmer
must handle MT7621 ECC/OOB and bad blocks. See README before flashing.
"""
import argparse
import hashlib
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import zlib

BOOT = Path(__file__).resolve().parents[1] / 'bootloader/cudy-wr1300s-128mb-nand'
BOARD = 'cudy_wr1300s-128mb-nand'
FLASH = 128 << 20


def backup(path):
    data = path.read_bytes()
    if len(data) != 65536:
        raise SystemExit(f'{path}: expected a 64 KiB NOR partition')
    return data


def firmware(path):
    with tarfile.open(path, 'r:') as tar:
        def read(name, limit):
            member = tar.getmember(f'sysupgrade-{BOARD}/{name}')
            if not member.isfile() or not 0 < member.size <= limit:
                raise SystemExit(f'invalid {name} in sysupgrade')
            return tar.extractfile(member).read()

        if read('CONTROL', 4096).strip() != f'BOARD={BOARD}'.encode():
            raise SystemExit('wrong sysupgrade board')
        kernel = read('kernel', 6 << 20)
        root = read('root', FLASH - 0x800000)
    if (kernel[:4] != bytes.fromhex('27051956') or
            zlib.crc32(kernel[64:]) != int.from_bytes(kernel[24:28], 'big') or
            root[:4] != b'hsqs'):
        raise SystemExit('expected a valid uImage and a SquashFS root')
    ubinize = shutil.which('ubinize') or shutil.which('ubinize', path='/usr/sbin:/sbin')
    if not ubinize:
        raise SystemExit('install mtd-utils for ubinize')
    with tempfile.TemporaryDirectory() as tmp:
        (Path(tmp)/'root').write_bytes(root)
        (Path(tmp)/'ubi.cfg').write_text('''[rootfs]
mode=ubi
vol_id=0
vol_type=dynamic
vol_name=rootfs
image=root
[data]
mode=ubi
vol_id=1
vol_type=dynamic
vol_name=rootfs_data
vol_size=126976
vol_flags=autoresize
''')
        subprocess.run([ubinize, '-o', 'ubi', '-p', '128KiB', '-m', '2048',
                        '-Q', '0x57523133', 'ubi.cfg'], cwd=tmp, check=True)
        return kernel, (Path(tmp)/'ubi').read_bytes()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--factory', type=Path, required=True)
    parser.add_argument('--bdinfo', type=Path, required=True)
    parser.add_argument('--sysupgrade', type=Path, help='preinstall OpenWrt, otherwise boot via TFTP')
    parser.add_argument('-o', '--output', type=Path, required=True)
    args = parser.parse_args()
    boot = (BOOT/'u-boot-mt7621.bin').read_bytes()
    if len(boot) > 0x100000 or hashlib.sha256(boot).hexdigest() != (BOOT/'sha256sums').read_text().split()[0]:
        parser.error('invalid bootloader size or checksum')
    factory, bdinfo = backup(args.factory), backup(args.bdinfo)
    if factory[:2] != b'\x03\x76' or factory[0x8000:0x8002] != b'\x63\x76':
        parser.error('missing MT7603/MT7663 EEPROM IDs in factory')
    mac = bdinfo[0xde00:0xde06]
    if mac == bytes(6) or mac[0] & 1:
        parser.error('invalid MAC at bdinfo offset 0xde00')
    img = bytearray(b'\xff') * FLASH
    img[:len(boot)] = boot
    img[0x100000:0x110000] = factory
    img[0x180000:0x190000] = bdinfo
    if args.sysupgrade:
        try:
            kernel, ubi = firmware(args.sysupgrade)
        except (tarfile.TarError, KeyError) as err:
            parser.error(f'expected a {BOARD} sysupgrade archive: {err}')
        if len(ubi) > FLASH - 0x800000:
            parser.error('UBI too large')
        img[0x200000:0x200000+len(kernel)] = kernel
        img[0x800000:0x800000+len(ubi)] = ubi
    with args.output.open('xb') as out:
        out.write(img)


if __name__ == '__main__':
    main()
