# AGENTS.md

Guidance for AI coding agents working in this repository.

## What this project is

**openwrt-patched-builds** (GitHub: `stavultras/openwrt-patched-builds`, local dir
`~/autobuilds`) produces *unofficial* OpenWrt sysupgrade images for hardware-modified
routers. A GitHub Actions workflow (daily cron, plus `push`/`pull_request` runs that skip
Markdown-only changes via `paths-ignore: ['**.md']`) watches for new OpenWrt stable
releases, applies device-tree modifications to the official ImageBuilder output, and
publishes a `vX.Y.Z` GitHub Release. There is no application code to run locally — the "product" is the
workflow plus the patches/overlays/scripts it consumes.

Supported boards (each = one matrix entry in the workflow):

| Board / mod | Target | Profile | Image name |
|---|---|---|---|
| Cudy WR3000 v1, 16→64 MB NOR | mediatek/filogic | `cudy_wr3000-v1` | `cudy_wr3000-v1-64mb-nor` |
| Cudy WR3000 v1, NOR→128 MB SPI-NAND (ESMT F50L1G41LB) | mediatek/filogic | `cudy_wr3000s-v1-ubootmod` (reused!) | `cudy_wr3000-v1-128mb-nand` |
| Cudy SP30W v1 (no mod; pre-merge board support from PR #24584) | mediatek/filogic | `cudy_sp30w-v1` (added by patch to `filogic.mk`) | `cudy_sp30w-v1` |
| netis NX30 V2, soldered USB 2.0 (VBUS on GPIO 14) | mediatek/filogic | `netis_nx30v2` | `netis_nx30-v2-usb` |
| Xiaomi Mi Router 4A Gigabit Edition v2, 16→32 MB NOR (Breed or U-Boot) | ramips/mt7621 | `xiaomi_mi-router-4a-gigabit-v2` | `xiaomi_mi-router-4a-gigabit-v2-32mb` |
| Xiaomi Mi Router 4A Gigabit Edition v2, 16→64 MB NOR (U-Boot only; Breed can't do 64 MB) | ramips/mt7621 | `xiaomi_mi-router-4a-gigabit-v2` | `xiaomi_mi-router-4a-gigabit-v2-64mb` |

## Repository layout

- `.github/workflows/build.yml` — the whole CI pipeline (single file, all boards in a matrix).
- `patches/*.patch` — git-format patches against upstream OpenWrt DTS files. **Not applied
  at build time** (except SP30W, which applies its patch inside the ImageBuilder to add
  the `filogic.mk` profile and patch base-files); they document the change and are
  dry-run-checked against each new release's sources so upstream drift fails the build
  for human review.
- `overlays/*.dtso` — DTBO overlays that make the *equivalent* change to the stock DTB in
  the ImageBuilder. This is what actually gets applied. **Every patch has a matching
  overlay; when you change one, change the other.**
- `scripts/lzma-loader.py` — `repack`: swaps the LZMA(vmlinux+DTB) stream inside a prebuilt
  ramips `uimage-lzma-loader` kernel (new stream must fit in the old space; only lc/lp/pb
  must match, tries progressively stronger encoder settings). `contains`: verifies a final
  image embeds the patched DTB (verbatim in FIT, or inside the LZMA stream).
- `scripts/recovery-fit.sh` — rebuilds the official `initramfs-recovery.itb` with the
  patched DTB (ImageBuilder can't build initramfs images). Used for the WR3000 NAND board's
  TFTP recovery.
- `scripts/wr3000-nand-dump.py` — user-facing tool: assembles a full 128 MB NAND programmer
  image from the repo's BL2/FIP + the *user's own* Factory/bdinfo dumps, optionally
  preinstalling OpenWrt in UBI (`--sysupgrade`, needs `ubinize` from mtd-utils).
- `bootloader/cudy-wr3000-v1-128mb-nand/` — committed BL2 (`*-preloader.bin`) and FIP
  (`*-bl31-uboot.fip`) + `sha256sums`, built **once**, not by CI. `build.sh [VER]` rebuilds
  them reproducibly from OpenWrt sources (official `mt7981-cudy-ddr3` BL2, official BL31 +
  U-Boot with `469-add-cudy_wr3000-v1-nand.patch`). Needs aarch64 cross-toolchain, TF-A
  fiptool, etc. — see the script header.
- `files/cudy-wr3000-v1-128mb-nand/etc/uci-defaults/99-...` — first-boot fixups passed via
  ImageBuilder `FILES=`: the NAND image reuses the WR3000**S** ubootmod board name, so this
  removes `lan4` from bridges and sets WR3000 v1 LEDs. Guarded by a `/tmp/sysinfo/model`
  check — keep that guard.
- `README.md` — user documentation (flashing warnings, first-install procedure, layout).
- `LICENSE` — GPL-2.0 (same as OpenWrt).

## How the build works (per matrix entry)

1. **Keepalive** (scheduled runs only): re-enables the workflow via the API so GitHub's
   60-day inactivity rule never disables the daily cron. Don't remove it.
2. **Version gate**: latest stable from `downloads.openwrt.org/.versions.json`; skip if
   release `vX.Y.Z` exists, unless manual dispatch with `force=true`. On push/PR runs
   `force` is unset, so they only build when a new upstream release has appeared.
3. **Patch check**: fetch the upstream files listed in the patch's `--- a/` (pre-image)
   lines at tag `vX.Y.Z` (`/dev/null` new files are skipped), `patch --dry-run`. Failure
   here means upstream changed the board — review and update *both* patch and overlay;
   never silence the check.
4. **Patch DTB**: `dtc` compiles the overlay, `fdtoverlay` applies it to the stock DTB
   (`dtb_donor` overrides the donor DTB for SP30W), `fdtput -r` deletes `delete_nodes`,
   then every line of `checks` (`<node> <prop> <expected>`) is asserted with `fdtget`.
   For `cudy-sp30w-v1` it also applies the patch to the ImageBuilder, stages patched
   base-files into `ib/sp30w-files` (`FILES=`), installs the patched DTB under
   `mt7981b-cudy-sp30w-v1`, derives its `.its` from WR3000 v1, and regenerates
   `.targetinfo` / `.profiles.mk` so the new profile is visible to `make image`.
5. **Kernel fix-up** (ImageBuilder never rebuilds the kernel, so embedded DTBs would stay
   stock):
   - `kernel: fit` (WR3000 NOR): rebuild the kernel FIT from the shipped `.its` with the
     patched DTB; reuse the official FIT's `timestamp` as `SOURCE_DATE_EPOCH` so rebuilds
     are byte-identical.
   - `kernel: lzma-loader` (Xiaomi/ramips): `scripts/lzma-loader.py repack`.
   - `kernel: ''` (NX30, WR3000 NAND): DTB goes into the sysupgrade FIT directly, nothing
     to do.
6. **IMAGE_SIZE**: sed-raise `IMAGE_SIZE :=` in the profile's `image/*.mk` where the mod
   enlarges the firmware partition; verified with grep afterwards.
7. `make image PROFILE=... PACKAGES=... [FILES=...]` — packages always include `luci`
   (ImageBuilder omits it by default), plus `kmod-usb3` for the NX30.
8. **Recovery** (`recovery: true`, NAND board only): download the official recovery ITB,
   sha256-check it, rebuild with `recovery-fit.sh`.
9. **Collect & verify**: rename output files by replacing the *profile* substring with
   `image_name`; assert every image contains the patched DTB via
   `lzma-loader.py contains`. Upload artifacts.
10. **Release job**: sha256sums + fixed notes, `gh release delete` (with `--cleanup-tag`)
    then `gh release create v$VER`. This delete+create is how "re-release" works.

## Conventions and hard rules

- **Naming**: image file names are `<image_name>-squashfs-sysupgrade.{bin,itb}`.
  `image_name` follows `<vendor>_<model>-v<N>-<mod>` (e.g. `cudy_wr3000-v1-64mb-nor`).
  Patch file names mirror the image names (`Cudy-WR3000-V1-64MB-NOR.patch`). Human-readable
  model names (DTB `model`, README, release notes) look like "Cudy WR3000 v1 64MB NOR",
  "netis NX30 V2 USB" (lowercase *netis* is intentional), "Xiaomi Mi Router 4A Gigabit
  Edition v2 32MB/64MB NOR". Renaming anything means updating **all** of: matrix entry
  (`image_name`, `checks`), patch, overlay, patch file name, README table, release notes
  heredoc in the workflow.
- **Never commit build outputs**: no images (`*.bin`, `*.itb`), no `sha256sums`, no
  ImageBuilder trees, no `test-images/`, no full NAND dumps (they contain user-unique
  Factory/bdinfo). `.gitignore` already covers this; the only committed binaries are the
  bootloader BL2/FIP + their sha256sums (explicit `!` exceptions). Clean up local test
  downloads when done.
- **No attended sysupgrade**: `luci-app-attendedsysupgrade` is deliberately excluded — it
  would fetch stock images and undo the hardware mods. Never add it.
- **Reproducibility**: when rebuilding FITs, always carry over the official image's
  timestamp via `SOURCE_DATE_EPOCH` (both `build.yml` and `bootloader/.../build.sh` do).
- **Commits**: short imperative subject lines (see `git log`). **Never add
  `Co-Authored-By: Claude ...` or any AI attribution trailer** — the user has amended and
  force-pushed commits to remove these. Push to `origin` (GitHub) only when asked; the
  user's typical flow is "push it and re-release" = push, then trigger the workflow
  manually with `force=true` (or let it re-release via the delete+create step).
- **Safety wording**: these images can brick unmodified boards. Keep the flashing
  warnings/disclaimer in README and release notes intact; per-image "Do NOT flash on
  stock 16 MB boards" style notes matter.

## Adding a new board / mod

1. Write `patches/<Name>.patch` against the upstream DTS (git-format, `+++ b/target/linux/...`).
2. Write the equivalent `overlays/<name>.dtso` (header comment referencing the patch).
3. Add a matrix entry in `build.yml`: `name`, `id`, `target`, `profile`, `image_name`,
   `dtb` (the `image-<dtb>.dtb` base name), `patch`, `overlay`, `kernel`
   (`fit` / `lzma-loader` / `''` — inspect how the stock kernel embeds the DTB),
   `delete_nodes`, `image_size` (new firmware partition size, e.g. `64576k`), `packages`,
   `checks` (model string + key partition/regulator/node properties).
4. If the board needs first-boot fixups, add `files/<id>/etc/uci-defaults/...` and set
   `files:`; if it needs TFTP recovery, set `recovery: true`.
5. Update the README table and the release-notes heredoc in the `release` job.
6. Test via manual workflow dispatch (optionally pinned `version`); confirm the DTB
   checks and the `contains` verification pass before releasing.

## Local testing

There is no local build target; testing means reproducing CI steps or dispatching the
workflow. Tools used: `device-tree-compiler` (dtc, fdtoverlay, fdtput, fdtget),
`u-boot-tools` (mkimage, dumpimage), `zstd`, `python3`, `mtd-utils` (ubinize, for the NAND
dump script), `gh` CLI, `jq`, `patch`, `curl`. Quick local sanity checks:

```sh
dtc -@ -I dts -O dtb -o /tmp/o.dtbo overlays/<name>.dtso   # overlay compiles
python3 -m py_compile scripts/*.py
sh -n scripts/recovery-fit.sh bootloader/*/build.sh
```

To dry-run a patch against a release, mirror the workflow's "Check patch against
upstream sources" step (fetch `--- a/` paths from `raw.githubusercontent.com/openwrt/openwrt/v$VER/`).
The scripts are self-documenting — read their header docstrings before changing them.
