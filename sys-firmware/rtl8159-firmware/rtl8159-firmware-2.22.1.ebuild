# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{11..15} )

inherit python-any-r1

# Tag of the mirror that carries Realtek's driver ${PV}
MY_PV="${PV}-1"

DESCRIPTION="PHY firmware for Realtek RTL8159 10GbE USB adapters, built from Realtek's driver"
HOMEPAGE="https://github.com/bb-qq/r8152"
SRC_URI="https://github.com/bb-qq/r8152/archive/refs/tags/${MY_PV}.tar.gz -> realtek-r8152-${MY_PV}.tar.gz"
S="${WORKDIR}/r8152-${MY_PV}"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~amd64"
# Realtek publishes the microcode only as an array in its GPL driver source
# and has not licensed a binary for linux-firmware: build it, don't ship it.
RESTRICT="bindist"

BDEPEND="${PYTHON_DEPS}"

# Output for this version's source; update it on a bump
FW_SHA256="3113cdf4bce6b8c8bdf8a2b78d2aa85234ae1a0ab4739b965da2405fb9dc5f66"

src_compile() {
	"${EPYTHON}" "${FILESDIR}"/rtl8159-fw.py r8152.c rtl8159-1.fw || die
	echo "${FW_SHA256}  rtl8159-1.fw" | sha256sum -c - || die "unexpected firmware image"
}

src_install() {
	insinto /lib/firmware/rtl_nic
	doins rtl8159-1.fw
}

pkg_postinst() {
	elog "The in-kernel r8152 driver (Linux 7.2 or later) loads this firmware when it"
	elog "probes the adapter. Without it the link stops at 5 Gb/s. To load it now"
	elog "(this drops the link): modprobe -r r8152 && modprobe r8152"
}
