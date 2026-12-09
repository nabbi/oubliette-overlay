# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CRATES=""
# the newest rust-version among the dependencies, 2026-12-09
RUST_MIN_VER="1.95.0"
# checks for a new release only from Help > Check for Updates
CRAFT_UPDATE_CHECK="none"

inherit craft-app

DESCRIPTION="LoopCraft: music production studio and beat maker in pure Rust"
# not on getartcraft.com/apps yet (2026-12-09)
HOMEPAGE="https://github.com/storytold/loopcraft"

# crate licenses beyond the eclass's, 2026-12-09
LICENSE+=" UbuntuFontLicense-1.0"

# alsa-sys (cpal) links libasound
DEPEND="media-libs/alsa-lib"
RDEPEND+=" ${DEPEND}"
