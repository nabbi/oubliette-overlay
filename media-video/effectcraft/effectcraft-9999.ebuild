# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CRATES=""
# the newest rust-version among the dependencies, 2026-12-09
RUST_MIN_VER="1.95.0"

inherit craft-app

DESCRIPTION="EffectCraft: motion graphics and compositing written in pure Rust"

# crate licenses beyond the eclass's, 2026-12-09
LICENSE+=" BSD-2"

# alsa-sys (cpal) links libasound
DEPEND="media-libs/alsa-lib"
RDEPEND+=" ${DEPEND}"
