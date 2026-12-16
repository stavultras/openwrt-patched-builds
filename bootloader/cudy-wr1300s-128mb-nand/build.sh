#!/bin/sh
# U-Boot v2026.07, mipsel-linux-gnu-gcc, binman (python3-pyelftools,
# python3-setuptools, swig), bison, flex, libssl-dev, libgnutls28-dev.
# Optional offline inputs: UBOOT_GIT (local git repository), DDR_BLOB.
set -eu
cd "$(dirname "$0")"
rev=ece349ade2973e220f524ce59e59711cc919263f
export SOURCE_DATE_EPOCH=1783381843 CROSS_COMPILE=${CROSS_COMPILE:-mipsel-linux-gnu-}
mkdir -p work
if [ -z "${UBOOT_GIT:-}" ]; then
    UBOOT_GIT=work/u-boot
    [ -d "$UBOOT_GIT" ] || git clone --depth 1 -b v2026.07 https://github.com/u-boot/u-boot.git "$UBOOT_GIT"
fi
src=$(mktemp -d work/build.XXXXXX)
git -C "$UBOOT_GIT" archive "$rev" > "$src.tar"
tar xf "$src.tar" -C "$src"
rm "$src.tar"
if [ -n "${DDR_BLOB:-}" ]; then
    cp "$DDR_BLOB" "$src/mt7621_stage_sram.bin"
else
    curl -fsSL https://raw.githubusercontent.com/mtk-openwrt/mt7621-lowlevel-preloader/a03b07c60bf1ba4add9b671d32caa102fe948180/mt7621_stage_sram_noprint.bin -o "$src/mt7621_stage_sram.bin"
fi
echo "8ee419275144fc298e9444d413d98e965a55d283152a74ea6a1f8de79eb516b6  $src/mt7621_stage_sram.bin" | sha256sum -c
# The MT7621 header otherwise uses wall time even with SOURCE_DATE_EPOCH.
sed -i "s/image_set_time(hdr, time(NULL))/image_set_time(hdr, $SOURCE_DATE_EPOCH)/" "$src/tools/mtk_image.c"
sed -i 's/MediaTek MT7621 RFB (NAND)/Cudy WR1300S 128MB NAND/' "$src/arch/mips/dts/mediatek,mt7621-nand-rfb.dts"
cat config >> "$src/configs/mt7621_nand_rfb_defconfig"
cp wr1300s.env "$src/"
make -C "$src" -s mt7621_nand_rfb_defconfig
make -C "$src" -s -j"$(nproc)"
test "$(stat -c %s "$src/u-boot-mt7621.bin")" -le 1048576
cp "$src/u-boot-mt7621.bin" .
sha256sum u-boot-mt7621.bin > sha256sums
