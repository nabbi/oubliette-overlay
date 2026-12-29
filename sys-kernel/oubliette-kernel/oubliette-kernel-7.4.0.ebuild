# Copyright 2020-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

KERNEL_IUSE_GENERIC_UKI=1

inherit kernel-build toolchain-funcs verify-sig

BASE_P=linux-${PV%.*}
# The dist-kernel project has no 7.4 patchset or config yet; these are its
# newest 7.3 ones. Options new in 7.4 get their upstream defaults.
PATCHSET=linux-gentoo-patches-7.3.8
CONFIG_VER=7.3.5-gentoo
GENTOO_CONFIG_P=gentoo-kernel-config-g19
SHA256SUM_DATE=20261223

DESCRIPTION="Fork of sys-kernel/gentoo-kernel for series it does not carry yet"
HOMEPAGE="
	https://wiki.gentoo.org/wiki/Project:Distribution_Kernel
	https://www.kernel.org/
"
SRC_URI+="
	https://cdn.kernel.org/pub/linux/kernel/v$(ver_cut 1).x/${BASE_P}.tar.xz
	https://distfiles.gentoo.org/pub/proj/dist-kernel/patchsets/7.3/${PATCHSET}.tar.xz
	https://gitweb.gentoo.org/proj/dist-kernel/gentoo-kernel-config.git/snapshot/${GENTOO_CONFIG_P}.tar.bz2
	https://distfiles.gentoo.org/pub/proj/dist-kernel/config/fedora-kernel-config-${CONFIG_VER}.tar.xz
	verify-sig? (
		https://kernel.org/pub/linux/kernel/v$(ver_cut 1).x/sha256sums.asc
			-> linux-$(ver_cut 1).x-sha256sums-${SHA256SUM_DATE}.asc
	)
"
# x.y.0 is the bare tarball, later releases are a patch on top of it
if [[ $(ver_cut 3) != 0 ]]; then
	SRC_URI+="
		https://cdn.kernel.org/pub/linux/kernel/v$(ver_cut 1).x/patch-${PV}.xz
	"
fi
S=${WORKDIR}/${BASE_P}

KEYWORDS="~amd64"
IUSE="debug hardened"

# No PDEPEND on virtual/dist-kernel: ::gentoo's does not accept this package,
# see README.md.
BDEPEND="
	debug? ( dev-util/pahole )
	verify-sig? ( >=sec-keys/openpgp-keys-kernel-20250702 )
"

QA_FLAGS_IGNORED="
	usr/src/linux-.*/scripts/gcc-plugins/.*.so
	usr/src/linux-.*/vmlinux
"

VERIFY_SIG_OPENPGP_KEY_PATH=/usr/share/openpgp-keys/kernel.org.asc

src_unpack() {
	if use verify-sig; then
		local files=( "${BASE_P}.tar.xz" )
		[[ $(ver_cut 3) != 0 ]] && files+=( "patch-${PV}.xz" )

		cd "${DISTDIR}" || die
		verify-sig_verify_signed_checksums \
			"linux-$(ver_cut 1).x-sha256sums-${SHA256SUM_DATE}.asc" \
			sha256 "${files[*]}"
		cd "${WORKDIR}" || die
	fi

	default
}

src_prepare() {
	[[ $(ver_cut 3) != 0 ]] && eapply "${WORKDIR}/patch-${PV}"
	eapply "${WORKDIR}/${PATCHSET}"

	default

	cp "${WORKDIR}/fedora-kernel-config-${CONFIG_VER}/kernel-x86_64-fedora.config" .config || die

	# Not -gentoo-dist, so files never collide with sys-kernel/gentoo-kernel
	local myversion="-oubliette-dist"
	use hardened && myversion+="-hardened"
	echo "CONFIG_LOCALVERSION=\"${myversion}\"" > "${T}"/version.config || die

	local dist_conf_path="${WORKDIR}/${GENTOO_CONFIG_P}"
	local merge_configs=(
		"${T}"/version.config
		"${dist_conf_path}"/base.config
		"${dist_conf_path}"/6.12+.config
	)
	use debug || merge_configs+=(
		"${dist_conf_path}"/no-debug.config
	)
	if use hardened; then
		merge_configs+=( "${dist_conf_path}"/hardened-base.config )
		tc-is-gcc && merge_configs+=( "${dist_conf_path}"/hardened-gcc-plugins.config )
		merge_configs+=( "${dist_conf_path}"/hardened-amd64.config )
	fi

	use secureboot && merge_configs+=(
		"${dist_conf_path}/secureboot.config"
		"${dist_conf_path}/zboot.config"
	)

	kernel-build_merge_configs "${merge_configs[@]}"
}
