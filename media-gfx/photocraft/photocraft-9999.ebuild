# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CRATES=""
RUST_MIN_VER="1.95.0"
# packaging/linux/package.sh builds the stable deb with HEIF/HEIC (pure Rust)
CRAFT_FEATURES="heif"
CRAFT_UPDATE_CHECK="custom"

inherit craft-app

DESCRIPTION="PhotoCraft: layered photo editor written in pure Rust"

# crate licenses beyond the eclass's, 2026-12-08
LICENSE+=" BSD-2 Boost-1.0 CC0-1.0 CDLA-Permissive-2.0 IJG"

src_prepare() {
	craft-app_src_prepare

	# Portage updates it: no check for a new release at start
	# (Help > Check for Updates still asks)
	craft-app_replace crates/ui-egui/src/updates_ui.rs \
		'if app.session.prefs().general.automatically_check_updates {' \
		'if false && app.session.prefs().general.automatically_check_updates {'
}

src_install() {
	craft-app_src_install
	dodoc docs/mcp.md docs/control-protocol.md
}
