# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# The npm dependencies, as `npm install --omit=dev --ignore-scripts` resolved
# them, from oubliette-distfiles: scripts/npm-dist-deps builds the tarball,
# and this pins the commit that added it.
DISTFILES_COMMIT="d14732c5e04a8a38944f96fd7f6c6a1842ba4938"

DESCRIPTION="pi, a minimal terminal coding agent"
HOMEPAGE="https://github.com/earendil-works/pi"
SRC_URI="
	https://registry.npmjs.org/@earendil-works/${PN}/-/${P}.tgz
	https://raw.githubusercontent.com/nabbi/oubliette-distfiles/${DISTFILES_COMMIT}/${CATEGORY}/${PN}/${P}-deps.tar.xz
"
S="${WORKDIR}/package"

LICENSE="MIT"
# npm dependencies
LICENSE+=" 0BSD Apache-2.0 BSD BlueOak-1.0.0 ISC"
SLOT="0"
KEYWORDS="~amd64"

# fd and ripgrep: pi downloads its own copies from GitHub when they aren't on
# PATH. libxcb: pi-tui's prebuilt clipboard module.
RDEPEND="
	>=net-libs/nodejs-22.19.0
	sys-apps/fd
	sys-apps/ripgrep
	x11-libs/libxcb
"

QA_PREBUILT="usr/lib*/node_modules/@earendil-works/${PN}/node_modules/@earendil-works/pi-tui/native/*"

src_unpack() {
	unpack ${P}.tgz
	cd "${S}" || die
	tar -xJf "${DISTDIR}/${P}-deps.tar.xz" --strip-components=1 || die
}

src_prepare() {
	default

	# pi-tui ships prebuilt modules for every platform; keep the one this
	# arch loads (native-platform.js: native/<os>/prebuilds/<os>-<arch>)
	local node_arch
	case ${ARCH} in
		amd64) node_arch=x64 ;;
		arm64) node_arch=arm64 ;;
		*) die "pi-tui has no prebuilt module for ${ARCH}" ;;
	esac
	local native=node_modules/@earendil-works/pi-tui/native
	find "${native}" -mindepth 1 -maxdepth 1 ! -name linux -exec rm -r {} + || die
	find "${native}"/linux/prebuilds -mindepth 1 -maxdepth 1 \
		! -name "linux-${node_arch}" -exec rm -r {} + || die
}

src_install() {
	# where `npm root -g` points, so tools that look for pi's package there
	# (typecheck against its types) find it
	local PI_DIR="/usr/$(get_libdir)/node_modules/@earendil-works/${PN}"

	# The whole package: pi reads its README, CHANGELOG, docs and examples
	# from here at run time.
	insinto "${PI_DIR}"
	doins -r .
	fperms +x "${PI_DIR}"/dist/bundle/cli.js
	dosym -r "${PI_DIR}"/dist/bundle/cli.js /usr/bin/pi
}

pkg_postinst() {
	# installed by Portage under a root-owned path, so `pi update` refuses and
	# says why; the version check on start stays on unless the user opts out
	elog "pi checks npm for a newer release on start. Portage updates this package;"
	elog "set PI_SKIP_VERSION_CHECK=1 to skip the check."
}
