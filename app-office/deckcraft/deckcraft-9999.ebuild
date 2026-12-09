# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CRATES=""
# the newest rust-version among the dependencies, 2026-12-09
RUST_MIN_VER="1.95.0"
CRAFT_UPDATE_CHECK="custom"

inherit craft-app

DESCRIPTION="DeckCraft: presentations and slide shows written in pure Rust"

# crate licenses beyond the eclass's, 2026-12-09
LICENSE+=" BSD-2 CDLA-Permissive-2.0"

# alsa-sys (cpal) links libasound
DEPEND="media-libs/alsa-lib"
RDEPEND+=" ${DEPEND}"

src_prepare() {
	craft-app_src_prepare

	# Portage updates it: no check for a new release at start
	# (Help > Check for Updates still asks)
	craft-app_replace crates/ui-egui/src/dialogs/updates_ui.rs \
		'app.updates_rt.enabled = true;' \
		'app.updates_rt.enabled = false;'
}
