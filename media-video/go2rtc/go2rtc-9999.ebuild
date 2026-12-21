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

	# the web UI's config editor saves to it
	insinto /etc/${PN}
	doins "${FILESDIR}"/${PN}.yaml
	fowners -R root:${PN} /etc/${PN}
	fperms 0750 /etc/${PN}
	fperms 0660 /etc/${PN}/${PN}.yaml

	newinitd "${FILESDIR}"/${PN}.initd ${PN}
	newconfd "${FILESDIR}"/${PN}.confd ${PN}
	systemd_dounit "${FILESDIR}"/${PN}.service
}

pkg_postinst() {
	if [[ -z ${REPLACING_VERSIONS} ]] ; then
		elog "Add your streams to /etc/${PN}/${PN}.yaml, or in the web UI at"
		elog "http://127.0.0.1:1984/ once the service runs. The API listens on"
		elog "localhost only: anyone who can reach it can run commands as the"
		elog "${PN} user through exec: streams. Set api username/password before"
		elog "binding it to other addresses."
		if use ffmpeg ; then
			elog
			elog "H.265 transcoding needs media-video/ffmpeg[x265], VAAPI hardware"
			elog "transcoding media-video/ffmpeg[vaapi]."
		fi
	fi
}
