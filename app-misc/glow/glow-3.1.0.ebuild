# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit go-module shell-completion

DESCRIPTION="Render markdown on the CLI, with pizzazz"
HOMEPAGE="https://github.com/charmbracelet/glow"
SRC_URI="
	https://github.com/charmbracelet/${PN}/archive/refs/tags/v${PV}.tar.gz
		-> ${P}.gh.tar.gz
	https://github.com/gentoo-golang-dist/${PN}/releases/download/v${PV}/${P}-deps.tar.xz
"

LICENSE="MIT"
# Go dependencies
LICENSE+=" Apache-2.0 BSD MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

# go.mod: go 1.27.4
BDEPEND=">=dev-lang/go-1.27.4"

src_compile() {
	ego build -trimpath \
		-ldflags "-X main.Version=${PV}" \
		-o bin/${PN} .

	# glow probes /dev/tty for colours and the cursor position on start;
	# setsid detaches it so the generated files stay clean.
	local glow=( setsid -w bin/${PN} )
	"${glow[@]}" man > ${PN}.1 || die "generating the man page failed"
	local shell
	for shell in bash zsh fish; do
		"${glow[@]}" completion ${shell} > ${PN}.${shell} \
			|| die "generating the ${shell} completion failed"
	done
}

src_test() {
	ego test ./...
}

src_install() {
	dobin bin/${PN}
	doman ${PN}.1
	einstalldocs

	newbashcomp ${PN}.bash ${PN}
	newzshcomp ${PN}.zsh _${PN}
	newfishcomp ${PN}.fish ${PN}.fish
}
