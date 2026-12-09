# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CRATES=""
# the newest rust-version among the dependencies, 2026-12-09
RUST_MIN_VER="1.97.0"
# checks for a new release only from Help > Check for Updates
CRAFT_UPDATE_CHECK="none"

inherit craft-app

DESCRIPTION="Craft Anything: understand how any software works, and craft your own"

# crate licenses beyond the eclass's, 2026-12-09
LICENSE+=" 0BSD BSD-2 Boost-1.0 CDLA-Permissive-2.0 IJG UbuntuFontLicense-1.0"
