# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit go-module systemd

DESCRIPTION="Camera streaming server for RTSP, WebRTC, HomeKit, MSE, HLS and more"
HOMEPAGE="https://go2rtc.org https://github.com/AlexxIT/go2rtc"

if [[ ${PV} == 9999 ]] ; then
	inherit git-r3
	EGIT_REPO_URI="https://github.com/AlexxIT/go2rtc.git"
else
	# go mod vendor of the tag, from scripts/go-dist-vendor
	DISTFILES_COMMIT="1a3c9d5d9e85b2560f6b574bddbbbe6b4d921fc0"
	SRC_URI="
		https://github.com/AlexxIT/${PN}/archive/refs/tags/v${PV}.tar.gz
			-> ${P}.gh.tar.gz
		https://raw.githubusercontent.com/nabbi/oubliette-distfiles/${DISTFILES_COMMIT}/${CATEGORY}/${PN}/${P}-vendor.tar.xz
	"
	KEYWORDS="~amd64 ~arm64"
fi

LICENSE="MIT"
# Go dependencies
LICENSE+=" Apache-2.0 BSD BSD-2 EPL-2.0"
SLOT="0"
IUSE="+ffmpeg"

RESTRICT="mirror"

DEPEND="acct-group/go2rtc"
# ffmpeg: transcoding and the ffmpeg: sources, run as a child process
RDEPEND="
	${DEPEND}
	acct-user/go2rtc
	ffmpeg? ( media-video/ffmpeg[opus,x264] )
"
# go.mod: go 1.26.0
BDEPEND=">=dev-lang/go-1.26.0"

src_unpack() {
	if [[ ${PV} == 9999 ]] ; then
		git-r3_src_unpack
		# keep vendor/ out of git status, or --version says .dirty
		echo /vendor/ >> "${S}"/.git/info/exclude || die
		go-module_live_vendor
	else
		go-module_src_unpack
	fi
}

src_prepare() {
	# the version check in internal/app/app.go wants VCS data
	[[ ${PV} == 9999 ]] || eapply "${FILESDIR}"/${PN}-1.11.0-release-version.patch
	default
}

src_compile() {
	local -x CGO_ENABLED=0
	# a live build keeps its git revision: --version says 1.11.0+dev.<rev>
	[[ ${PV} == 9999 ]] && local -x GOFLAGS="${GOFLAGS} -buildvcs=true"
	ego build -trimpath -o ${PN} .
}

src_test() {
	# upstream's make test; pkg/webrtc and pkg/tcp tests bind local ports
	ego test ./... -timeout 120s
}

src_install() {
	dobin ${PN}
	einstalldocs

	# Permanent settings, read-only to go2rtc; the streams it rewrites go to
	# /var/lib/go2rtc/go2rtc.yaml, its home
	insinto /etc/${PN}
	doins "${FILESDIR}"/${PN}.yaml
	fowners root:${PN} /etc/${PN} /etc/${PN}/${PN}.yaml
	fperms 0750 /etc/${PN}
	fperms 0640 /etc/${PN}/${PN}.yaml
	# GO2RTC_API_PASSWORD, made by pkg_postinst or pkg_config
	keepdir /etc/${PN}/credentials
	fowners root:${PN} /etc/${PN}/credentials
	fperms 0750 /etc/${PN}/credentials

	newinitd "${FILESDIR}"/${PN}.initd ${PN}
	newconfd "${FILESDIR}"/${PN}.confd ${PN}
	systemd_dounit "${FILESDIR}"/${PN}.service
}

# Write a new API password: alphanumeric, as ZoneMinder's ZM_GO2RTC_PATH
# carries it in a URL
_go2rtc_new_password() {
	local f="${EROOT}"/etc/${PN}/credentials/GO2RTC_API_PASSWORD pw
	pw=$(LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 32)
	[[ ${#pw} -eq 32 ]] || die "could not make a password"
	( umask 0027 && printf '%s\n' "${pw}" > "${f}" ) || die
	chown root:${PN} "${f}" || die
	chmod 0640 "${f}" || die
}

pkg_postinst() {
	local f="${EROOT}"/etc/${PN}/credentials/GO2RTC_API_PASSWORD
	if [[ ! -s ${f} ]]; then
		_go2rtc_new_password
		elog "Made the API password in ${f}."
	fi

	if [[ -z ${REPLACING_VERSIONS} ]]; then
		elog "The API listens on 127.0.0.1:1984 and asks for user go2rtc and the"
		elog "password above, on loopback too (local_auth). Only the paths a live view"
		elog "and ZoneMinder use are open: not the web UI, /api/config or /api/restart,"
		elog "as whoever can write the config can run commands as ${PN}. RTSP is on"
		elog "loopback, as it has no password. See /etc/${PN}/${PN}.yaml to change this."
		elog "Add streams through the API, or in /var/lib/${PN}/${PN}.yaml."
	fi

	local v
	for v in ${REPLACING_VERSIONS}; do
		if ver_test ${v} -lt 1.11.0-r1; then
			ewarn "go2rtc now reads its streams from /var/lib/${PN}/${PN}.yaml and keeps"
			ewarn "/etc/${PN}/${PN}.yaml, locked down, for its settings. Move any streams"
			ewarn "you had in /etc/${PN}/${PN}.yaml there (owned by ${PN})."
			break
		fi
	done
}

pkg_config() {
	_go2rtc_new_password
	einfo "New API password in ${EROOT}/etc/${PN}/credentials/GO2RTC_API_PASSWORD."
	einfo "Restart ${PN}, and update the password where it is used, such as"
	einfo "ZoneMinder's ZM_GO2RTC_PATH (http://go2rtc:<password>@...)."
}
