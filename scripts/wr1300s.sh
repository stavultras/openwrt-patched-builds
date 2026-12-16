#!/bin/sh
# Run in the ImageBuilder directory before applying the WR1300S overlay.
set -eu
dtb=$1
phy=/ethernet@1e100000/mdio-bus/switch@1f/mdio/ethernet-phy@0
# ImageBuilder strips symbols. Resolve references by path, never by number.
if ! fdtget -l "$dtb" /__symbols__ >/dev/null 2>&1; then
    fdtput -c "$dtb" /__symbols__
fi
fdtput -t s "$dtb" /__symbols__ gpio /palmbus@1e000000/gpio@600
fdtput -t s "$dtb" /__symbols__ ethphy0 "$phy"
fdtput -d "$dtb" "$phy" interrupts
fdtput -d "$dtb" /regulator-vbus regulator-always-on

# Keep the donor radio packages, replace both NOR upgrade identifiers.
mk=target/linux/ramips/image/mt7621.mk
sed -i '/^define Device\/cudy_wr1300-v3$/,/^endef/ {
    s/Device\/dsa-migration/Device\/nand/
    s/IMAGE_SIZE := 15872k/KERNEL_SIZE := 6144k/
    s/SUPPORTED_DEVICES += .*/SUPPORTED_DEVICES := cudy,wr1300s-128mb-nand\
  BOARD_NAME := cudy_wr1300s-128mb-nand/
}' "$mk"
profile=$(sed -n '/^define Device\/cudy_wr1300-v3$/,/^endef/p' "$mk")
for line in '$(Device/nand)' 'KERNEL_SIZE := 6144k' 'SUPPORTED_DEVICES := cudy,wr1300s-128mb-nand' 'BOARD_NAME := cudy_wr1300s-128mb-nand'; do
    echo "$profile" | grep -Fx "  $line" >/dev/null || {
        echo "WR1300S ImageBuilder profile missing $line" >&2
        exit 1
    }
done
