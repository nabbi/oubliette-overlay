# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CRATES=""
# the newest rust-version among the dependencies, 2026-12-09
RUST_MIN_VER="1.95.0"
# checks for a new release only from Help > Check for Updates
CRAFT_UPDATE_CHECK="none"

inherit craft-app

DESCRIPTION="AniCraft: 2D animation editor written in pure Rust"

# crate licenses beyond the eclass's, 2026-12-09
LICENSE+=" BSD-2 IJG"

# alsa-sys (cpal) links libasound
DEPEND="media-libs/alsa-lib"
RDEPEND+=" ${DEPEND}"
