# openwrt-patched-builds

Unofficial OpenWrt sysupgrade images for hardware-modified routers, built automatically
with the official ImageBuilder whenever a new OpenWrt stable release appears.

> [!WARNING]
> **Unofficial builds, use at your own risk.** These images are not made or supported by the
> OpenWrt project or by Cudy/netis/Xiaomi. They are only for boards with the hardware modification
> described below. Flashing the wrong image, or any image on an unmodified board, can leave
> the router unbootable and need serial/recovery access to fix. Hardware modifications void
> the warranty. Everything here is provided "as is", without warranty of any kind; the author
> is not responsible for damaged devices or data loss.

| Image | Board | Modification | Patch |
|---|---|---|---|
| `*cudy_wr3000-v1-64mb-nor-squashfs-sysupgrade.bin` | Cudy WR3000 v1 | 16 MB NOR replaced by 64 MB NOR | [patches/Cudy-WR3000-V1-64MB-NOR.patch](patches/Cudy-WR3000-V1-64MB-NOR.patch) |
| `*cudy_wr3000-v1-128mb-nand-squashfs-sysupgrade.itb` | Cudy WR3000 v1 | 16 MB NOR replaced by 128 MB SPI-NAND (ESMT F50L1G41LB); OpenWrt BL2/U-Boot, [first install](#cudy-wr3000-v1-128-mb-nand-first-install) | [patches/Cudy-WR3000-V1-128MB-NAND.patch](patches/Cudy-WR3000-V1-128MB-NAND.patch) |
| `*cudy_sp30w-v1-squashfs-sysupgrade.bin` | Cudy SP30W v1 | None — stock 16 MB NOR board (OEM WR3000 v1); pre-merge board support from [PR #24584](https://github.com/openwrt/openwrt/pull/24584), [first install](#cudy-sp30w-v1-first-install) | [patches/Cudy-SP30W-V1.patch](patches/Cudy-SP30W-V1.patch) |
| `*cudy_wr1300s-128mb-nand-squashfs-sysupgrade.bin` | Cudy WR1300S | 128 MB parallel NAND, MT7621 U-Boot, [first install](#cudy-wr1300s-128-mb-nand-first-install) | [patches/Cudy-WR1300S-128MB-NAND.patch](patches/Cudy-WR1300S-128MB-NAND.patch) |
| `*netis_nx30-v2-usb-squashfs-sysupgrade.itb` | netis NX30 V2 | USB port soldered (USB 2.0, VBUS on GPIO 14) | [patches/netis-NX30-V2-USB.patch](patches/netis-NX30-V2-USB.patch) |
| `*xiaomi_mi-router-4a-gigabit-v2-32mb-squashfs-sysupgrade.bin` | Xiaomi Mi Router 4A Gigabit Edition v2 | 16 MB NOR replaced by 32 MB NOR; Breed or U-Boot | [patches/Xiaomi-R4A-Gigabit-V2-32MB.patch](patches/Xiaomi-R4A-Gigabit-V2-32MB.patch) |
| `*xiaomi_mi-router-4a-gigabit-v2-64mb-squashfs-sysupgrade.bin` | Xiaomi Mi Router 4A Gigabit Edition v2 | 16 MB NOR replaced by 64 MB NOR; [U-Boot and first install](#xiaomi-mi-router-4a-gigabit-edition-v2-64-mb-nor) (Breed doesn't support 64 MB) | [patches/Xiaomi-R4A-Gigabit-V2-64MB.patch](patches/Xiaomi-R4A-Gigabit-V2-64MB.patch) |

Download images from [Releases](../../releases). **Only flash the image matching your mod.**

Images are stock OpenWrt plus LuCI (and `kmod-usb3` on the NX30). Attended Sysupgrade is
deliberately not included: it would install stock images and undo the hardware mods.
Upgrade with the next image from this repo instead (keep settings works as usual).

## Cudy WR3000 v1 128 MB NAND: first install

The NAND board needs the OpenWrt bootloader, so the first install is a full NAND image
written with a programmer. Later upgrades are normal sysupgrades with
`*cudy_wr3000-v1-128mb-nand-squashfs-sysupgrade.itb`.

1. Before removing the NOR, back up the stock **Factory** (`mtd2`, Wi-Fi calibration) and
   **bdinfo** (`mtd3`, MAC addresses), 64 KB each. They are unique to your router.
2. Build the full 128 MB image from them (needs Python 3, and `ubinize` from mtd-utils
   for `--sysupgrade`):
   ```bash
   python3 scripts/wr3000-nand-dump.py --factory mtd2.Factory.bin --bdinfo mtd3.bdinfo.bin \
       --sysupgrade openwrt-X.Y.Z-mediatek-filogic-cudy_wr3000-v1-128mb-nand-squashfs-sysupgrade.itb \
       -o wr3000-128mb-nand.bin
   ```
   It holds BL2 and FIP from [`bootloader/cudy-wr3000-v1-128mb-nand`](bootloader/cudy-wr3000-v1-128mb-nand),
   your Factory and bdinfo, and OpenWrt preinstalled in UBI. Without `--sysupgrade` the UBI
   area is left empty; U-Boot then formats it and loads the recovery image over TFTP (step 4).
3. Write `wr3000-128mb-nand.bin` to the NAND **without the spare (OOB) area, with the chip's
   on-die ECC on** (the image is data only), and set the boot strap to SPI-NAND.
4. Recovery: U-Boot boots from TFTP when the UBI holds no system, or when reset is held
   at power-on. Set your PC to 192.168.1.254, serve
   `openwrt-mediatek-filogic-cudy_wr3000-v1-128mb-nand-initramfs-recovery.itb` (the release's
   `*-initramfs-recovery.itb`, renamed) over TFTP, then sysupgrade from the recovery system.

Layout (WR3000S v1 ubootmod): BL2 0x0, u-boot-env 0x100000, Factory 0x180000,
bdinfo 0x380000, FIP 0x3c0000, UBI 0x5c0000–end.
The image uses the `cudy_wr3000s-v1-ubootmod` profile (same NAND layout, BL2 and sysupgrade),
with the WR3000 v1 LEDs and 3 LAN ports in the DTB, so its board name is
`cudy,wr3000s-v1-ubootmod`. BL2 is the official OpenWrt `mt7981-cudy-ddr3` preloader;
the FIP is the official BL31 plus U-Boot built with
[`469-add-cudy_wr3000-v1-nand.patch`](bootloader/cudy-wr3000-v1-128mb-nand/469-add-cudy_wr3000-v1-nand.patch)
(`build.sh` in that folder rebuilds it).

## Cudy SP30W v1 first install

Cudy SP30W v1 is the ISP/OEM version of the WR3000 v1 (same MT7981B, 16 MB SPI-NOR,
256 MB RAM and MT7976CN Wi-Fi), but with 4 LAN ports and different LEDs. It needs
**no hardware modification**. These builds ship it before upstream merges
[openwrt/openwrt#24584](https://github.com/openwrt/openwrt/pull/24584) (DTS overlay on the
WR3000 v1 DTB, `Device/cudy_sp30w-v1` profile, and PR's `platform.sh`, `01_leds` and
`11_fix_wifi_mac` entries). The board identity is `cudy,sp30w-v1` (`cudy_sp30w-v1`),
with OEM `R137` also in `supported_devices`. Once an official OpenWrt release supports
SP30W v1, you can switch to official images.

The PR describes two ways to install from stock firmware:

1. **Via Cudy's RSA-signed intermediate migration image:**
   - Flash the intermediate migration image for SP30W v1 (sent by Cudy to the PR author;
     mirror linked in the PR: <https://drive.google.com/file/d/1kNdWJLd9laELPbylsjoFqVK2cQi6V0MW>).
   - **Do NOT use LuCI or `sysupgrade` from that migration firmware.** Cudy's OEM
     `platform.sh` does not list `cudy,sp30w-v1` in its SPI-NOR case and falls back to
     `nand_do_upgrade`, which fails on SPI-NOR.
   - Instead copy this repo's `*cudy_sp30w-v1-squashfs-sysupgrade.bin` over SSH and flash
     the `firmware` MTD partition with `mtd`:
     ```bash
     IMG=$(ls openwrt-*-cudy_sp30w-v1-squashfs-sysupgrade.bin)
     scp -O "$IMG" root@192.168.1.1:/tmp/fw.bin
     ssh root@192.168.1.1 'mtd -r write /tmp/fw.bin firmware'
     ```
   - After reboot, OpenWrt is at <http://192.168.1.1> (LuCI is included). Later updates
     are normal sysupgrades with this repo's `*cudy_sp30w-v1-squashfs-sysupgrade.bin`.
2. **Via UART & TFTP** (115200 8N1, LAN to PC at `192.168.1.88/24`, hold Reset while
   powering on for ~5 s, then interrupt U-Boot's failed TFTP download in the MTK console):
   needs an `initramfs-kernel.bin` built from the PR branch (not included in this release);
   see the [PR description](https://github.com/openwrt/openwrt/pull/24584) for the exact
   `setenv bootfile` / `tftpboot` / `bootm` commands and the stock-firmware TFTP recovery
   procedure (<https://drive.google.com/file/d/1LGbzaO-cfYHt4oXhUhQ4ZylMl72z_FGm>).

**Warning:** images from this repository are unofficial and not supported by OpenWrt or Cudy.
Do NOT flash the WR3000 v1 images on SP30W v1 (different LEDs and LAN port layout).

## Cudy WR1300S 128 MB NAND first install

**Experimental, tested in emulation only. Do NOT flash on stock 16 MB boards,
WR1300 v1/v2/v3 or SPI-NAND hardware.** This build targets an MT7621A WR1300S
with 128 MiB DDR3 and 128 MiB **parallel** SLC NAND (2 KiB pages, 64-byte OOB,
128 KiB erase blocks). It requires NAND wiring and the MT7621 NAND boot
straps. The WR3000 SPI-NAND bootloader and programming procedure are incompatible.

1. Back up the entire stock NOR. Save the two unique 64 KiB regions at
   `0x40000` (factory, MT7603 and MT7663 calibration) and `0xff0000` (bdinfo,
   base MAC at offset `0xde00`). Select partitions by name or offset because
   MTD numbering can vary.
2. Verify the release checksums. With Python 3 and `ubinize` from mtd-utils, run
   ```bash
   python3 scripts/wr1300s-nand-dump.py --factory factory.bin --bdinfo bdinfo.bin \
       --sysupgrade openwrt-X.Y.Z-ramips-mt7621-cudy_wr1300s-128mb-nand-squashfs-sysupgrade.bin \
       -o wr1300s-128mb-nand.bin
   ```
   Omit `--sysupgrade` for a bootloader-only install with your factory and
   bdinfo partitions. Keep this full dump private.
3. The output contains **data only**. Use a programmer that supports the
   MT7621 NAND controller's ECC and OOB layout. Preserve factory bad-block
   markers and partition offsets. **NMBM is disabled in both U-Boot and
   Linux.** UBI manages only its own region. The dump assumes good blocks
   in the populated ranges. If any are bad, stop and plan placement per
   partition before writing. A whole-chip skip-bad write can shift partitions.
4. For recovery, connect to LAN1 and serve the release's
   `*cudy_wr1300s-128mb-nand-initramfs-recovery.bin` as `wr1300s-recovery.bin`
   over TFTP from `192.168.1.254`. U-Boot uses `192.168.1.1` and tries TFTP
   if the kernel fails to load. To request recovery manually, interrupt
   autoboot on serial (115200 8N1) and enter `run recovery`. Copy the matching
   sysupgrade file into RAM and run `sysupgrade -n /tmp/firmware.bin` for the
   first installation. Use the same board's sysupgrade images for later updates.

| Offset | Size | Contents |
|---|---:|---|
| `0x000000` | 1 MiB | U-Boot SPL, DDR initialization and U-Boot |
| `0x100000` | 512 KiB | factory |
| `0x180000` | 512 KiB | bdinfo |
| `0x200000` | 6 MiB | Linux uImage |
| `0x800000` | 120 MiB | UBI with rootfs and rootfs_data |

The [bootloader directory](bootloader/cudy-wr1300s-128mb-nand) includes the
rebuild script for U-Boot v2026.07 with MediaTek's DDR initialization blob.
The environment is compiled in. ImageBuilder uses the WR1300 v3 radio packages
and kernel, with a WR1300S device tree, NAND sysupgrade hook, and dedicated
`cudy,wr1300s-128mb-nand` upgrade identity. The recovery image includes the
same device tree and upgrade hook.

## Xiaomi Mi Router 4A Gigabit Edition v2 64 MB NOR

Use [U-Boot 2026.07](bootloader/xiaomi-mi-router-4a-gigabit-v2-64mb/u-boot-mt7621.bin)
for the MT7621 board with 128 MiB DDR3 and a **64 MiB W25Q512JV** SPI-NOR.
Verify it against [sha256sums](bootloader/xiaomi-mi-router-4a-gigabit-v2-64mb/sha256sums).
**Do NOT flash on stock 16 MB boards or upload the bootloader to LuCI.**
Tested in emulation only. Keep the original flash and a verified backup.

For first installation, assemble the new flash with a programmer using these
byte offsets. Start with erased flash and preserve the router's own data.

| Offset | Length | Contents |
|---|---:|---|
| `0x000000` | 192 KiB | `u-boot-mt7621.bin`, already padded |
| `0x030000` | 64 KiB | Leave erased for U-Boot to initialize its environment |
| `0x040000` | 64 KiB | Original Bdata |
| `0x050000` | 64 KiB | Original factory (Wi-Fi calibration and MAC addresses) |
| `0x060000` | 1152 KiB | Reserved for crash, cfg_bak and overlay |
| `0x180000` | 64000 KiB | `*xiaomi_mi-router-4a-gigabit-v2-64mb-squashfs-sysupgrade.bin`, then erased space |

On first boot U-Boot reads the MAC from factory and saves its environment.
With a blank environment it can report a bad CRC and no Ethernet before
this step. Let it finish saving, then restart before using TFTP.
For later upgrades use only the 64 MB sysupgrade file. To reinstall from
the serial boot menu (115200 8N1), connect LAN1 and serve that file from `192.168.1.254` as
`openwrt-ramips-mt7621-xiaomi_mi-router-4a-gigabit-v2-64mb-squashfs-sysupgrade.bin`
and select **Load system via TFTP then write to flash**. U-Boot uses `192.168.1.1`.

The [build script](bootloader/xiaomi-mi-router-4a-gigabit-v2-64mb/build.sh)
pins U-Boot, OpenWrt's MediaTek patches and the DDR initialization blob.
The SPI driver uses bank switching above 16 MiB to keep the flash in the
three-byte addressing mode required by the boot ROM after a restart.

## How it works

`.github/workflows/build.yml` runs daily and, for every new stable release:

1. Checks that each patch in `patches/` still applies to that release's DTS (otherwise the build fails for review).
2. Applies the equivalent overlay from `overlays/` to the stock DTB in the ImageBuilder.
3. Puts the patched DTB into the prebuilt kernel where it is embedded (rebuilds the FIT on filogic;
   on WR1300S repacks the LZMA uImage with `scripts/wr1300s-uimage.py`;
   on Xiaomi swaps the compressed kernel+DTB inside the lzma-loader with `scripts/lzma-loader.py`),
   raises `IMAGE_SIZE` where needed, and runs `make image`.
4. Verifies the final image contains the patched DTB and publishes a `vX.Y.Z` release.
   For the WR3000 NAND board it also rebuilds the official `initramfs-recovery.itb` with the
   patched DTB (`scripts/recovery-fit.sh`), since ImageBuilder can't build initramfs images.

A keepalive step re-enables the workflow on every scheduled run, so GitHub's
60-day inactivity rule does not switch the daily check off.

When you change a patch, update the matching overlay too. Run manually from the Actions tab
(optionally with a specific version and `force` to rebuild an existing release).

## License

Patches, overlays and workflow are licensed under [GPL-2.0](LICENSE), the same as OpenWrt.
The released images contain OpenWrt and are subject to its licenses; their sources are at
[github.com/openwrt/openwrt](https://github.com/openwrt/openwrt) (tag matching the release)
plus the patches in this repo.
