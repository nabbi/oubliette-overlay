# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_SINGLE_IMPL=1
DISTUTILS_USE_PEP517=meson-python
PYTHON_COMPAT=( python3_{12..15} )
PYTHON_REQ_USE="threads(+)"
inherit distutils-r1

# VapourSynth embeds a pinned glslang through a meson wrap; vendor it so the
# build stays offline. Bump together with subprojects/glslang.wrap.
GLSLANG_TAG="vulkan-sdk-1.4.357.0"

DESCRIPTION="Video processing framework with a Python scripting interface"
HOMEPAGE="https://www.vapoursynth.com/ https://github.com/vapoursynth/vapoursynth"
SRC_URI="
	https://github.com/vapoursynth/vapoursynth/archive/R${PV}.tar.gz -> ${P}.tar.gz
	https://github.com/KhronosGroup/glslang/archive/refs/tags/${GLSLANG_TAG}.tar.gz
		-> glslang-${GLSLANG_TAG}.tar.gz
"
S="${WORKDIR}/${PN}-R${PV}"

LICENSE="LGPL-2.1+ Apache-2.0 BSD BSD-2 MIT"
SLOT="0/4"
KEYWORDS="~amd64"
RESTRICT="test"

RDEPEND="
	>=media-libs/zimg-3.0.5
"
DEPEND="
	${RDEPEND}
	dev-util/vulkan-headers
"
BDEPEND="
	>=dev-build/meson-1.3.0
	$(python_gen_cond_dep '>=dev-python/cython-3.3.0[${PYTHON_USEDEP}]')
	virtual/pkgconfig
"

src_prepare() {
	mv "${WORKDIR}/glslang-${GLSLANG_TAG}" subprojects/glslang || die
	# what meson's wrap patch_directory would overlay after a download
	cp -r subprojects/packagefiles/glslang/. subprojects/glslang/ || die
	distutils-r1_src_prepare
}

python_configure_all() {
	DISTUTILS_ARGS=(
		--wrap-mode=nodownload
		-Db_lto=false
		-Denable_x86_asm=$(usex amd64 true false)
	)
}

src_install() {
	distutils-r1_src_install

	local vsdir="$(python_get_sitedir)/vapoursynth"
	# mpv's vf_vapoursynth dlopen()s libvsscript.so by soname, and pkg-config
	# needs the .pc on its default path; R7x+ keeps both inside site-packages.
	dosym -r "${vsdir}/libvsscript.so" "/usr/$(get_libdir)/libvsscript.so"
	dosym -r "${vsdir}/pkgconfig/vapoursynth.pc" "/usr/$(get_libdir)/pkgconfig/vapoursynth.pc"
	dosym -r "${vsdir}/vspipe" /usr/bin/vspipe
}
