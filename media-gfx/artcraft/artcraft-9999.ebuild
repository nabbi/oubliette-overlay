# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Live only: upstream tags a release every few weeks and the Tauri app is
# built from main between them, so there is no snapshot ebuild. Studio is a
# client: generation runs on ArtCraft's servers and the connected providers.
CRATES=""
# edition 2024 crates; the newest rust-version in Cargo.lock as of 2026-12-08
RUST_MIN_VER="1.95.0"

inherit cargo desktop git-r3 xdg

DESCRIPTION="ArtCraft Studio: AI image and video creation (Tauri desktop app)"
HOMEPAGE="
	https://getartcraft.com/
	https://github.com/storytold/artcraft
"
EGIT_REPO_URI="https://github.com/storytold/artcraft.git"

LICENSE="|| ( MIT Apache-2.0 )"
# Dependent crate licenses, Linux build of the artcraft crate as of 2026-12-08
# (BoringSSL is built from boring-sys2, SQLite from libsqlite3-sys)
LICENSE+="
	Apache-2.0 Apache-2.0-with-LLVM-exceptions BSD BSD-2
	CDLA-Permissive-2.0 IJG ISC LGPL-3 MIT MPL-2.0 openssl Unicode-3.0
	Unicode-DFS-2016 ZLIB
"
SLOT="0"

DEPEND="
	dev-libs/glib:2
	net-libs/libsoup:3.0
	net-libs/webkit-gtk:4.1
	sys-apps/dbus
	virtual/zlib:=
	x11-libs/cairo
	x11-libs/gdk-pixbuf:2
	x11-libs/gtk+:3
	x11-libs/pango
"
RDEPEND="${DEPEND}"
# cmake and clang (bindgen) build BoringSSL for boring-sys2; npm builds the
# frontend Tauri embeds
BDEPEND="
	dev-build/cmake
	llvm-core/clang
	net-libs/nodejs[npm]
	virtual/pkgconfig
"

src_unpack() {
	git-r3_src_unpack

	# Network is only available in src_unpack, so fetch both dependency
	# trees here. --ignore-scripts as in upstream's Linux release workflow.
	pushd "${S}"/frontend >/dev/null || die
	npm ci --ignore-scripts --no-audit --no-fund --no-update-notifier \
		--cache "${T}"/npm-cache || die "npm ci failed"
	popd >/dev/null || die

	# cargo.eclass runs cargo fetch/vendor in the current directory
	pushd "${S}" >/dev/null || die
	cargo_live_src_unpack
	popd >/dev/null || die
}

src_compile() {
	# The frontend Tauri embeds (tauri.conf.json build.frontendDist).
	# beforeBuildCommand only runs under the tauri CLI, so build it here.
	# `nx run artcraft:build` is this npm script (vite build, no dependsOn);
	# nx itself runs tasks in a pseudo-terminal, which portage has none of.
	pushd frontend/apps/artcraft >/dev/null || die
	npm run build --no-update-notifier || die "frontend build failed"
	popd >/dev/null || die

	# queries are checked against the committed .sqlx cache
	export SQLX_OFFLINE=true
	# custom-protocol is what `tauri build` adds: without it the binary loads
	# the dev server at localhost:5173 instead of the embedded frontend
	cargo_src_compile -p artcraft --features tauri/custom-protocol
}

src_test() {
	export SQLX_OFFLINE=true
	cargo_src_test -p artcraft --features tauri/custom-protocol
}

src_install() {
	dobin "$(cargo_target_dir)"/artcraft

	local icons=crates/desktop/artcraft/icons s
	for s in 32 64 128; do
		newicon -s ${s} ${icons}/${s}x${s}.png ai.artcraft.app.png
	done
	newicon -s 256 "${icons}/128x128@2x.png" ai.artcraft.app.png

	# the desktop file Tauri's deb bundler writes, named for the metainfo's
	# launchable
	cat > "${T}"/ai.artcraft.app.desktop <<-EOF || die
		[Desktop Entry]
		Type=Application
		Name=ArtCraft
		Comment=AI image and video creation
		Exec=artcraft
		Icon=ai.artcraft.app
		Terminal=false
		Categories=Graphics;
		StartupWMClass=artcraft
	EOF
	domenu "${T}"/ai.artcraft.app.desktop

	insinto /usr/share/metainfo
	doins packaging/linux/ai.artcraft.app.metainfo.xml

	dodoc README.md
}

pkg_postinst() {
	xdg_pkg_postinst

	if [[ -z ${REPLACING_VERSIONS} ]]; then
		elog "ArtCraft Studio needs an ArtCraft account; images and video are"
		elog "generated on ArtCraft's servers and the providers you connect."
		elog "If the window draws wrong, try WEBKIT_DISABLE_DMABUF_RENDERER=1."
	fi
}
