#!/bin/bash
# Build the 192 KiB boot partition for the 64 MiB W25Q512JV.
# Requires mipsel-linux-gnu-gcc, make, bison, flex, swig, python3-pyelftools,
# python3-setuptools, libssl-dev, libgnutls28-dev, git, patch and curl.
# Optional offline inputs: UBOOT_GIT and OPENWRT_GIT (local git repositories
# containing the pinned revisions), DDR_BLOB (mt7621_stage_sram_noprint.bin).
set -euo pipefail
export LC_ALL=C CROSS_COMPILE=${CROSS_COMPILE:-mipsel-linux-gnu-}
for var in UBOOT_GIT OPENWRT_GIT DDR_BLOB; do
    if [[ -n ${!var:-} ]]; then
        printf -v "$var" '%s' "$(realpath "${!var}")"
    fi
done
cd "$(dirname "$0")"
uboot=ece349ade2973e220f524ce59e59711cc919263f  # v2026.07
openwrt=745bf59e9d0257a85ba6c66c25392c7c9b800479
pkg=package/boot/uboot-mediatek
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
src=$tmp/u-boot
mkdir "$src"

# Export only the pinned trees, leaving local checkouts untouched.
if [[ -z ${UBOOT_GIT:-} ]]; then
    UBOOT_GIT=$tmp/uboot.git
    git clone --bare --depth 1 -b v2026.07 https://github.com/u-boot/u-boot.git "$UBOOT_GIT"
fi
if [[ -z ${OPENWRT_GIT:-} ]]; then
    OPENWRT_GIT=$tmp/openwrt.git
    git init -q --bare "$OPENWRT_GIT"
    git -C "$OPENWRT_GIT" fetch --depth 1 https://github.com/openwrt/openwrt.git "$openwrt"
fi
SOURCE_DATE_EPOCH=$(git -C "$UBOOT_GIT" show -s --format=%ct "$uboot")
export SOURCE_DATE_EPOCH
git -C "$UBOOT_GIT" archive "$uboot" | tar -x -C "$src"
git -C "$OPENWRT_GIT" archive "$openwrt" "$pkg" | tar -x -C "$tmp"
for patch in "$tmp/$pkg"/patches/*.patch; do
    patch -d "$src" -p1 -s --no-backup-if-mismatch < "$patch"
done

blob=$src/mt7621_stage_sram.bin
if [[ -n ${DDR_BLOB:-} ]]; then
    cp "$DDR_BLOB" "$blob"
else
    url=$(sed -n 's/^MT7621_LOWLEVEL_PRELOADER_URL:=//p' "$tmp/$pkg/Makefile")
    curl -fsSL "${url}mt7621_stage_sram_noprint.bin" -o "$blob"
fi
echo "8ee419275144fc298e9444d413d98e965a55d283152a74ea6a1f8de79eb516b6  $blob" | sha256sum -c
cp xiaomi,mi-router-4a-gigabit-v2.dts "$src/arch/mips/dts/"
cp mt7621_xiaomi_mi-router-4a-gigabit-v2_defconfig "$src/configs/"
mkdir -p "$src/defenvs"
cp xiaomi_mi-router-4a-gigabit-v2_env "$src/defenvs/"
make -C "$src" -s mt7621_xiaomi_mi-router-4a-gigabit-v2_defconfig
make -C "$src" -s -j"$(nproc)"

image=$src/u-boot-mt7621.bin
size=$(stat -c %s "$image")
(( size > 0 && size <= 0x30000 )) || { echo "Invalid U-Boot size: $size" >&2; exit 1; }
head -c "$((0x30000 - size))" /dev/zero | tr '\000' '\377' >> "$image"
cp "$image" u-boot-mt7621.bin
sha256sum u-boot-mt7621.bin > sha256sums
