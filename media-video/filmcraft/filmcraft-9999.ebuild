# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CRATES=""
# the newest rust-version among the dependencies, 2026-12-09
RUST_MIN_VER="1.95.0"
# as packaging/linux/package.sh builds the stable release: Kokoro voices
# for Text to Speech, downloaded when first used
CRAFT_FEATURES="filmcraft/neural-voices"

inherit craft-app

DESCRIPTION="FilmCraft: nonlinear video editor written in pure Rust"

# crate licenses beyond the eclass's, 2026-12-09
LICENSE+=" BSD-2 Boost-1.0 CC0-1.0 CDLA-Permissive-2.0"

# alsa-sys (cpal) links libasound
DEPEND="media-libs/alsa-lib"
RDEPEND+=" ${DEPEND}"
