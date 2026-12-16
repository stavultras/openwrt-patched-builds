# The stock MT7621 platform.sh routes unknown boards to NOR upgrades.
REQUIRE_IMAGE_METADATA=1

platform_check_image() {
	[ "$(board_name)" = cudy,wr1300s-128mb-nand ] &&
		nand_do_platform_check cudy_wr1300s-128mb-nand "$1"
}

platform_do_upgrade() {
	[ "$(board_name)" = cudy,wr1300s-128mb-nand ] || return 1
	nand_do_upgrade "$1"
}
