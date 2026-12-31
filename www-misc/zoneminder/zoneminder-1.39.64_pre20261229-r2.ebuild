# Copyright 2023-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit perl-functions readme.gentoo-r1 cmake flag-o-matic systemd tmpfiles optfeature

DESCRIPTION="full-featured, open source, state-of-the-art video surveillance software system"
HOMEPAGE="https://www.zoneminder.com/"

MY_PV_MM=$(ver_cut 1-2)
MY_PV_P=$(ver_cut 3-)
# USE=apiv2-php: the API v2 at /zm/api is zm-php-api, layered over web/api
# before CMake runs (its tools/zm-overlay.sh). Live ebuilds take its main
# branch; the others the tarball of release v${ZM_PHP_API_PV} (unpacks to
# zm-php-api-${ZM_PHP_API_PV}/).
ZM_PHP_API_URI="https://github.com/nabbi/zm-php-api"
ZM_PHP_API_PV="2.0.0-rc.3"

if [[ ${PV} == 9999 || ${MY_PV_P} == 9999 ]]; then
	inherit git-r3
	EGIT_REPO_URI="https://github.com/ZoneMinder/zoneminder"
	# <series>.9999 follows release-<series>, 9999 follows master
	if [[ ${PV} != 9999 ]]; then
		EGIT_BRANCH="release-${MY_PV_MM}"
	fi
else
	# Snapshot ebuilds (<version.txt>_pre<commit date>, scripts/snapshot.sh)
	# take an untagged upstream commit, MY_ZM_COMMIT; releases take the tag.
	MY_ZM_COMMIT="1b31512e6d70631cdd210d4223aff7be4c9025a8"

	# Portage normally handles the pinned submodule releases fine,
	# however upstream had multiple regressions from accidentally touching them,
	# so we re-pin here to avoid breaking our gentoo builds
	MY_CRUD_V="14292374ccf1328f2d5db20897bd06f99ba4d938"
	MY_CAKEPHP_V="ea90c0cd7f6e24333a90885e563b5d30b793db29"
	MY_RTSP_V="a8781ec608d0252d4752b64fe2b199b35bcc1695"
	MY_CXXURL_V="eaf46c0207df24853a238d4499e7f4426d9d234c"

	if [[ -n ${MY_ZM_COMMIT} ]]; then
		MY_ZM_URI="https://github.com/ZoneMinder/${PN}/archive/${MY_ZM_COMMIT}.tar.gz"
		S="${WORKDIR}/${PN}-${MY_ZM_COMMIT}"
	else
		MY_ZM_URI="https://github.com/ZoneMinder/${PN}/archive/refs/tags/${PV}.tar.gz"
	fi

	SRC_URI="
		${MY_ZM_URI} -> ${P}.tar.gz
		apiv2-cake? (
			https://github.com/FriendsOfCake/crud/archive/${MY_CRUD_V}.tar.gz -> Crud-${MY_CRUD_V}.tar.gz
			https://github.com/ZoneMinder/CakePHP-Enum-Behavior/archive/${MY_CAKEPHP_V}.tar.gz -> \
				CakePHP-Enum-Behavior-${MY_CAKEPHP_V}.tar.gz
		)
		https://github.com/ZoneMinder/RtspServer/archive/${MY_RTSP_V}.tar.gz -> RtspServer-${MY_RTSP_V}.tar.gz
		https://github.com/chmike/CxxUrl/archive/${MY_CXXURL_V}.tar.gz -> CxxUrl-${MY_CXXURL_V}.tar.gz
		apiv2-php? (
			${ZM_PHP_API_URI}/releases/download/v${ZM_PHP_API_PV}/zm-php-api-${ZM_PHP_API_PV}.tar.gz
		)"

fi

LICENSE="GPL-2"
SLOT="0"
# first webserver in the list is the default, users will need to disable to select others
IUSE_WEB_SERVER="apache2 nginx"
# API v2 at /zm/api: upstream's CakePHP, or zm-php-api in its place
IUSE_API_V2="apiv2-cake apiv2-php"
IUSE="apiv3 curl gcrypt +mmap mqtt test +${IUSE_WEB_SERVER} +${IUSE_API_V2}"
# libvlc capture: 1.38 only. Master removed it (upstream b0645ae51,
# 2026-10-10) and its CMake no longer reads ZM_NO_LIBVLC.
if ! [[ ${PV} == 9999 || ${MY_PV_MM} == 1.39 ]]; then
	IUSE+=" vlc"
	DEPEND_VLC="vlc? ( media-video/vlc[live] )"
fi
REQUIRED_USE="
	^^ ( ${IUSE_WEB_SERVER} )
	^^ ( ${IUSE_API_V2} )
"
# USE=test runs zm-php-api's unit tests only (src_test)
RESTRICT="!test? ( test )"

DEPEND_WEB_SERVER="
apache2? ( www-servers/apache )
nginx? (
	www-servers/nginx:*
	www-misc/fcgiwrap
	www-servers/spawn-fcgi
	www-servers/multiwatch
)
"

# Database client. The C++ daemons link the MySQL client library and the Perl
# scripts need a DBI driver; both are chosen together.
#   default      dev-db/mysql-connector-c + dev-perl/DBD-mysql
#   USE=mariadb  dev-db/mariadb-connector-c + dev-perl/DBD-MariaDB (master
#                only: ZoneMinder's Perl prefers DBD::MariaDB when it is
#                installed since upstream ddb5c9321, 2026-08-20, not in 1.38)
# Workarounds, with their reasons:
# - dev-perl/DBD-mysql[mysql(+)]: DBD::mysql 5 builds only against the MySQL 8
#   client library; with USE=mariadb it fails in dbdimp.c (Gentoo bug 931628,
#   still open 2026-11). The USE dependency makes portage say so before the
#   build instead of failing half way through. A MariaDB *server* is fine with
#   this client library; it is what dev-db/mariadb itself prefers.
# - dev-db/mysql-connector-c is named here rather than reached through
#   DBD-mysql: ZoneMinder's CMake links it directly.
# - dev-db/mariadb-connector-c installs libmariadb.so and /usr/include/mariadb
#   only; ZoneMinder's CMake finds those with
#   files/${PN}-1.38.5-mariadb-connector.patch (PATCHES below) on 1.38.
#   Master has the same change since 401f37da3 (PR #5495, 2026-11-08), so 9999
#   and 1.39 snapshots from then on take no patch (it no longer applies there).
#   On 1.38 the patch only matters when both libraries are present.
if [[ ${PV} == 9999 || ${MY_PV_MM} == 1.39 ]]; then
	IUSE+=" mariadb"
	DEPEND_DB="
	!mariadb? (
		dev-db/mysql-connector-c:=
		dev-perl/DBD-mysql[mysql(+)]
	)
	mariadb? (
		dev-db/mariadb-connector-c:=
		dev-perl/DBD-MariaDB
	)
	"
else
	DEPEND_DB="
	dev-db/mysql-connector-c:=
	dev-perl/DBD-mysql[mysql(+)]
	"
fi

# dev-lang/php[unicode] is mbstring: master calls mb_strlen() unguarded when a
# password is set (web/includes/auth.php passwordProblem()); 1.38 only uses it
# behind extension_loaded('mbstring').
DEPEND="
app-eselect/eselect-php
dev-cpp/nlohmann_json
dev-lang/perl:=
>=dev-lang/php-8.0:*[curl,gd,inifile,intl,pdo,mysql,mysqli,sockets,sysvipc,unicode]
dev-libs/libpcre2
dev-perl/Archive-Zip
dev-perl/Class-Std-Fast
dev-perl/Data-Dump
dev-perl/Date-Manip
dev-perl/Data-UUID
dev-perl/DBI
dev-perl/IO-Socket-Multicast
dev-perl/SOAP-WSDL
dev-perl/Sys-CPU
dev-perl/Sys-MemInfo
dev-perl/URI-Encode
dev-perl/libwww-perl
dev-perl/Number-Bytes-Human
dev-perl/JSON-MaybeXS
dev-perl/Crypt-Eksblowfish
dev-perl/HTTP-Lite
dev-perl/MIME-Lite
dev-perl/MIME-tools
dev-perl/X10
dev-perl/XML-LibXML
dev-perl/DateTime
dev-perl/Device-SerialPort
dev-php/pecl-apcu:*
sys-auth/polkit
virtual/zlib
>=media-video/ffmpeg-5:=[x264,x265,jpeg2k]
virtual/httpd-php:*
media-libs/libjpeg-turbo:0
virtual/perl-ExtUtils-MakeMaker
virtual/perl-Getopt-Long
virtual/perl-Sys-Syslog
virtual/perl-Time-HiRes
curl? ( net-misc/curl )
gcrypt? ( dev-libs/libgcrypt:0= )
dev-libs/openssl:=
mmap? ( dev-perl/Sys-Mmap )
mqtt? ( app-misc/mosquitto )
${DEPEND_VLC}
${DEPEND_WEB_SERVER}
${DEPEND_DB}
"
# webserver is a build time depend; we need the user/group to already exist

RDEPEND="
	${DEPEND}
	apiv3? ( www-misc/zm-api )
"
# USE=neolink (master only): neolink:// Source Paths for Reolink cameras that
# only speak Baichuan (TCP 9000; no RTSP, ONVIF or HTTP). Master has them
# since 11bab2166 (PR #9046), so the flag only pulls in media-video/neolink,
# which ZoneMinder runs one of per such monitor on loopback.
if [[ ${PV} == 9999 || ${MY_PV_MM} == 1.39 ]]; then
	IUSE+=" neolink"
	RDEPEND+=" neolink? ( >=media-video/neolink-0.6.3_p20261204 )"
fi
# USE=go2rtc: WebRTC and MSE live view through go2rtc (Go2RTCEnabled per
# monitor, ZM_GO2RTC_PATH in Options > System), built in since 1.37.67. zmc
# registers each monitor's streams through go2rtc's API, which rewrites its
# config file; media-video/go2rtc's is writable by its service user.
IUSE+=" go2rtc"
RDEPEND+=" go2rtc? ( media-video/go2rtc )"
# USE=v4l (master only): local cameras go through libv4l2, which converts
# formats ZoneMinder can't decode (old gspca webcams). Upstream links it when
# it finds it (f47395b70, PR #9136, 2026-12-24). Other local cameras work
# without it.
if [[ ${PV} == 9999 || ${MY_PV_MM} == 1.39 ]]; then
	IUSE+=" v4l"
	DEPEND+=" v4l? ( media-libs/libv4l:= )"
	RDEPEND+=" v4l? ( media-libs/libv4l:= )"
fi
# USE=audiomotion (master only): the audio visualization on the Watch,
# Montage, Event and Monitor pages is drawn by audioMotion-analyzer, which
# upstream leaves out because it is AGPL-3.0-or-later
# (web/skins/classic/assets/audioMotion-analyzer/src/help.txt). Without it
# those pages say 'Requires installation of the file "skins/classic/assets/
# audioMotion-analyzer/src/audioMotion-analyzer.js"'. The file is the ES
# module src/audioMotion-analyzer.js from the npm package (86 KB; GitHub's tag
# tarball carries 46 MB of demo media for the same file). AUDIOMOTION_PV must equal
# SUPPORTED_AUDIO_MOTION_ANALYZER_VERSION in skins/classic/js/
# audioMotionAnalyzer.js: src_prepare checks it.
if [[ ${PV} == 9999 || ${MY_PV_MM} == 1.39 ]]; then
	AUDIOMOTION_PV="4.5.4"
	IUSE+=" +audiomotion"
	LICENSE+=" audiomotion? ( AGPL-3+ )"
	SRC_URI+="
		audiomotion? (
			https://registry.npmjs.org/audiomotion-analyzer/-/audiomotion-analyzer-${AUDIOMOTION_PV}.tgz
		)"
fi
BDEPEND="test? ( apiv2-php? ( dev-lang/php:*[cli] ) )"

MY_ZM_WEBDIR=/usr/share/zoneminder/www
# where src_unpack puts zm-php-api: the live checkout, or the release tarball's directory
if [[ ${PV} == 9999 || ${MY_PV_P} == 9999 ]]; then
	ZM_PHP_API_S="${WORKDIR}/zm-php-api"
else
	ZM_PHP_API_S="${WORKDIR}/zm-php-api-${ZM_PHP_API_PV}"
fi

pkg_setup() {
	if use nginx ; then
		MY_WEB_USER=nginx
		MY_WEB_GROUP=nginx
		MY_WEB_INITD=nginx
	elif use apache2 ; then
		MY_WEB_USER=apache
		MY_WEB_GROUP=apache
		MY_WEB_INITD=apache2
	fi
	# allow the user to override
	[[ -n "${ZM_WEBSRV_USER}" ]] && MY_WEB_USER=${ZM_WEBSRV_USER}
	[[ -n "${ZM_WEBSRV_GROUP}" ]] && MY_WEB_GROUP=${ZM_WEBSRV_GROUP}
	[[ -n "${ZM_WEBSRV_INITD}" ]] && MY_WEB_INITD=${ZM_WEBSRV_INITD}
	# bail if web user:group not set
	if [[ -z "${MY_WEB_USER}" || -z "${MY_WEB_GROUP}" ]]; then
		die "no web server configured"
	fi

	export MY_WEB_USER MY_WEB_GROUP MY_WEB_INITD
}

src_unpack() {
	if [[ ${PV} == 9999 || ${MY_PV_P} == 9999 ]]; then
		git-r3_src_unpack
		if use apiv2-php; then
			local repo="${ZM_PHP_API_REPO_URI:-${ZM_PHP_API_URI}.git}"
			git-r3_fetch "${repo}" "refs/heads/${ZM_PHP_API_BRANCH:-main}" zm-php-api
			git-r3_checkout "${repo}" "${ZM_PHP_API_S}" zm-php-api
		fi
		if in_iuse audiomotion && use audiomotion; then
			unpack audiomotion-analyzer-${AUDIOMOTION_PV}.tgz
		fi
	else
		default
	fi
}

# CMake: find MariaDB Connector/C by its own names (see DEPEND_DB above).
# Merged on master as 401f37da3 (PR #5495); 1.38 still needs the patch.
if [[ ${PV} != 9999 && ${MY_PV_MM} != 1.39 ]]; then
	PATCHES=(
		"${FILESDIR}/${PN}-1.38.5-mariadb-connector.patch"
	)
fi

src_prepare() {
	cmake_src_prepare

	# Probe runs arp-scan through pkexec; upstream's polkit action names
	# /usr/sbin/arp-scan, net-analyzer/arp-scan installs /usr/bin/arp-scan.
	sed -i "s:/usr/sbin/arp-scan:${EPREFIX}/usr/bin/arp-scan:" \
		misc/com.zoneminder.arp-scan.policy.in || die
	grep -q "${EPREFIX}/usr/bin/arp-scan" misc/com.zoneminder.arp-scan.policy.in \
		|| die "arp-scan polkit policy path not updated"

	# Master (9999, 1.39 snapshots): our security fixes that upstream has not
	# merged yet, in order (scripts/security-patches.sh). The set is empty
	# when everything is merged (2026-11-08: all 19 were, checked against
	# master 855683051); eapply dies on an empty directory, so apply only
	# when there is something to apply.
	if [[ ${PV} == 9999 || ${MY_PV_MM} == 1.39 ]]; then
		if compgen -G "${FILESDIR}/master-security/*.patch" >/dev/null; then
			# This snapshot predates the modern skin: skip the fixes to it.
			local p
			for p in "${FILESDIR}"/master-security/*.patch; do
				grep -q '^--- a/web/skins/modern/' "${p}" && continue
				eapply "${p}"
			done
		fi
	fi

	if use apiv2-php; then
		# Replaces web/api (CakePHP and its plugins) and CakePHP's CMake hooks.
		# Web server configurations stay as they are: api/app/webroot/index.php
		# forwards to the new front controller.
		"${ZM_PHP_API_S}"/tools/zm-overlay.sh "${S}" || die "zm-php-api overlay failed"
	fi

	if in_iuse audiomotion && use audiomotion; then
		local am_want
		am_want=$(sed -n "s/^window\.SUPPORTED_AUDIO_MOTION_ANALYZER_VERSION = '\(.*\)';/\1/p" \
			web/skins/classic/js/audioMotionAnalyzer.js) || die
		if [[ ${am_want} != "${AUDIOMOTION_PV}" ]]; then
			local am_msg="ZoneMinder wants audioMotion-analyzer '${am_want}', the ebuild fetches ${AUDIOMOTION_PV}"
			# live: install it anyway, the Monitor page then reports the mismatch
			if [[ ${PV} == 9999 || ${MY_PV_P} == 9999 ]]; then
				ewarn "${am_msg}"
			else
				die "${am_msg}: bump AUDIOMOTION_PV"
			fi
		fi
		cp "${WORKDIR}/package/src/audioMotion-analyzer.js" \
			web/skins/classic/assets/audioMotion-analyzer/src/ || die
	fi

	if ! [[ ${PV} == 9999 || ${MY_PV_P} == 9999 ]]; then
		if use apiv2-cake; then
			rmdir "${S}/web/api/app/Plugin/Crud" || die
			mv "${WORKDIR}/crud-${MY_CRUD_V}" "${S}/web/api/app/Plugin/Crud" || die

			rmdir "${S}/web/api/app/Plugin/CakePHP-Enum-Behavior" || die
			mv "${WORKDIR}/CakePHP-Enum-Behavior-${MY_CAKEPHP_V}" "${S}/web/api/app/Plugin/CakePHP-Enum-Behavior" || die
		fi

		rmdir "${S}/dep/RtspServer" || die
		mv "${WORKDIR}/RtspServer-${MY_RTSP_V}" "${S}/dep/RtspServer" || die

		rmdir "${S}/dep/CxxUrl" || die
		mv "${WORKDIR}/CxxUrl-${MY_CXXURL_V}" "${S}/dep/CxxUrl" || die
	fi
}

src_configure() {
	append-cxxflags -D__STDC_CONSTANT_MACROS
	perl_set_version
	export TZ=UTC # bug 630470

	if ! use gcrypt; then
		sed -i '/find_library(GCRYPT_LIBRARIES/d' CMakeLists.txt || die
	fi

	mycmakeargs=(
		-DZM_TMPDIR=/var/tmp/zm
		-DZM_SOCKDIR=/run/zm
		-DZM_RUNDIR=/run/zm
		-DZM_PATH_ZMS="/zm/cgi-bin/nph-zms"
		-DZM_LOGDIR=/var/log/zm
		-DZM_CACHEDIR=/var/cache/zoneminder
		-DZM_CONTENTDIR=/var/lib/zoneminder
		-DZM_CONFIG_DIR="/etc/zm"
		-DZM_CONFIG_SUBDIR="/etc/zm/conf.d"
		-DZM_WEB_USER=${MY_WEB_USER}
		-DZM_WEB_GROUP=${MY_WEB_GROUP}
		-DZM_WEBDIR=${MY_ZM_WEBDIR}
		-DZM_NO_MMAP="$(usex mmap OFF ON)"
		-DZM_NO_X10=OFF
		-DZM_NO_CURL="$(usex curl OFF ON)"
		-DZM_NO_MQTT="$(usex mqtt OFF ON)"
		-DZM_JWT_BACKEND=jwt_cpp
		-DZM_CRYPTO_BACKEND=openssl
		-DZM_NO_RTSPSERVER=OFF
		# Found on the build host otherwise; Probe falls back to the ARP
		# table without it. arp-scan is an optfeature (pkg_postinst).
		-DZM_PATH_ARP_SCAN="${EPREFIX}/usr/bin/arp-scan"
	)
	if in_iuse vlc; then
		mycmakeargs+=( -DZM_NO_LIBVLC="$(usex vlc OFF ON)" )
	fi
	# Master: ZoneMinder uses neolink when it is an executable file at this
	# path. Named here so the build host's PATH does not decide it; set
	# without USE=neolink too, for a neolink installed some other way.
	if [[ ${PV} == 9999 || ${MY_PV_MM} == 1.39 ]]; then
		mycmakeargs+=(
			-DZM_PATH_NEOLINK="${EPREFIX}/usr/bin/neolink"
			-DZM_NO_LIBV4L2="$(usex v4l OFF ON)"
		)
	fi

	cmake_src_configure

}

src_test() {
	# ZoneMinder's own suite needs -DBUILD_TEST_SUITE and hardware; only
	# zm-php-api's DB-free unit tests run here, against this tree's web/includes.
	if use apiv2-php; then
		ZM_SRC="${S}" "${ZM_PHP_API_S}"/tests/run.sh || die "zm-php-api tests failed"
	fi
}

# Uncomment the /api/v3 proxy block between the BEGIN/END markers: "#code"
# and "#    code" lose the "#", prose comments ("# text") stay
zm_enable_api_v3() {
	sed -i -e '/# BEGIN api\/v3/,/# END api\/v3/s/^\(\s*\)#\([^ ]\|    \)/\1\2/' "$1" || die
}

src_install() {
	cmake_src_install

	rm -rf "${ED}/usr/cmake"

	# decompress manpages installed by upstream
	if [[ -d "${ED}/usr/share/man" ]]; then
		find "${ED}/usr/share/man" -type f -name "*.gz" -exec gunzip {} \;
	fi

	# the log directory, can contain passwords - limit access
	keepdir /var/log/zm
	fperms 0750 /var/log/zm
	fowners ${MY_WEB_USER}:${MY_WEB_GROUP} /var/log/zm

	# the logrotate script
	insinto /etc/logrotate.d
	newins distros/ubuntu2004/zoneminder.logrotate zoneminder

	# now we duplicate the work of zmlinkcontent.sh
	keepdir /var/lib/zoneminder /var/lib/zoneminder/images /var/lib/zoneminder/events

	# set perms/owners per dir, to keep .keep files root owned
	fperms 0775 /var/lib/zoneminder /var/lib/zoneminder/images /var/lib/zoneminder/events
	fowners ${MY_WEB_USER}:${MY_WEB_GROUP} /var/lib/zoneminder /var/lib/zoneminder/images /var/lib/zoneminder/events

	# the configuration file
	fperms 0640 /etc/zm/zm.conf
	fowners root:${MY_WEB_GROUP} /etc/zm/zm.conf
	## can't use fperms / fowners with file globs
	chmod 0640 "${ED}"/etc/zm/conf.d/*.conf
	chown root:${MY_WEB_GROUP} "${ED}"/etc/zm/conf.d/*.conf

	# init scripts etc
	cp "${FILESDIR}"/init.d-r1 "${T}"/init.d || die
	sed -i "${T}"/init.d -e "s:%WWW_SERVER%:${MY_WEB_INITD}:g" \
		-e "s/%ZM_OWNER%/${MY_WEB_USER}:${MY_WEB_GROUP}/g" || die
	newinitd "${T}"/init.d zoneminder

	# systemd unit file
	# Requires -> Wants for weak depend, don't mess with the TZ Environment
	sed -i "${BUILD_DIR}"/misc/zoneminder.service -e 's/Requires=/Wants=/' -e '/Environment=TZ=:/d' || die
	systemd_newunit "${BUILD_DIR}"/misc/zoneminder.service zoneminder.service
	# /run/zm and /var/tmp/zm for the unit, which runs as the web user (the
	# OpenRC script makes them itself)
	newtmpfiles "${BUILD_DIR}"/misc/zoneminder-tmpfiles.conf zoneminder.conf

	# apache2 conf file
	if use apache2; then
		cp "${FILESDIR}"/zoneminder_vhost.include "${T}"/zoneminder_vhost.include || die
		sed -i "${T}"/zoneminder_vhost.include -e "s:%ZM_WEBDIR%:${MY_ZM_WEBDIR}:g" || die
		use apiv3 && zm_enable_api_v3 "${T}"/zoneminder_vhost.include
		dodoc "${FILESDIR}"/zoneminder_vhost.conf "${T}"/zoneminder_vhost.include
	fi

	# nginx conf files
	if use nginx; then
		cp "${FILESDIR}"/zoneminder.nginx.conf "${T}"/zoneminder.nginx.conf || die
		use apiv3 && zm_enable_api_v3 "${T}"/zoneminder.nginx.conf
		dodoc "${T}"/zoneminder.nginx.conf
		dodoc "${FILESDIR}"/zoneminder.php-fpm.conf
		dodoc "${FILESDIR}"/zoneminder.nginx.fastcgi_params
		newconfd "${FILESDIR}"/spawn-fcgi.zoneminder.confd spawn-fcgi.zoneminder
		newinitd "${FILESDIR}"/spawn-fcgi.zoneminder.initd spawn-fcgi.zoneminder
	fi

	dodoc CHANGELOG.md CONTRIBUTING.md README.md

	perl_delete_packlist

	README_GENTOO_SUFFIX="-r1"
	readme.gentoo_create_doc

	if use apiv2-php; then
		newdoc "${ZM_PHP_API_S}"/README.md zm-php-api-README.md
		newdoc "${ZM_PHP_API_S}"/docs/install.md zm-php-api-install.md
		newdoc "${ZM_PHP_API_S}"/SECURITY.md zm-php-api-SECURITY.md
		# API v2 reference (OpenAPI + a Redoc page), served at /zm/api-docs/v2/
		insinto "${MY_ZM_WEBDIR}"/api-docs/v2
		doins "${ZM_PHP_API_S}"/docs/openapi/{index.html,openapi.json}
	fi
	if use apiv2-php || use apiv3; then
		zm_api_docs_index > "${T}"/api-docs-index.html || die
		insinto "${MY_ZM_WEBDIR}"/api-docs
		newins "${T}"/api-docs-index.html index.html
	fi
}

# /zm/api-docs/: links to the API references this build serves
zm_api_docs_index() {
	cat <<-EOF
	<!doctype html>
	<html lang="en">
	<head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
	<title>ZoneMinder API docs</title></head>
	<body>
	<h1>ZoneMinder API documentation</h1>
	<ul>
	EOF
	use apiv2-php && cat <<-EOF
	<li><a href="v2/">API v2</a> at <code>/zm/api</code> (zm-php-api, CakePHP compatible):
	 <a href="v2/openapi.json">OpenAPI document</a></li>
	EOF
	use apiv3 && cat <<-EOF
	<li><a href="v3/">API v3</a> at <code>/zm/api/v3</code> (zm-api), in Swagger UI:
	 <a href="v3/openapi.json">OpenAPI document</a></li>
	EOF
	cat <<-EOF
	</ul>
	</body>
	</html>
	EOF
}

pkg_postinst() {
	tmpfiles_process zoneminder.conf
	readme.gentoo_print_elog

	if use apiv2-php; then
		local api=${EROOT}${MY_ZM_WEBDIR}/api
		elog "API v2 (apiversion $(sed -n "s/.*const API_VERSION = '\([^']*\)'.*/\1/p" \
			"${api}"/src/Controller/HostController.php 2>/dev/null)) at /zm/api is served by"
		elog "zm-php-api $(cat "${api}"/VERSION 2>/dev/null), in place of CakePHP. Existing web server"
		elog "configurations keep working; see /usr/share/doc/${PF}/zm-php-api-install.md"
		elog "for routing /zm/api to api/dispatch.php directly."
	fi

	if use apiv3; then
		elog "API v3 (www-misc/zm-api) runs next to API v2 as its own service on 127.0.0.1:8080."
		elog "The web server example under /usr/share/doc/${PF} has the /zm/api/v3 proxy"
		elog "block enabled; a copy already in /etc needs it added by hand."
		elog "Then follow the zm-api install notes (emerge --config www-misc/zm-api, zm-api-db bridge)."
	fi

	if in_iuse neolink && use neolink; then
		elog "USE=neolink: an FFmpeg monitor with Source Path"
		elog "    neolink://host[:port][/main|/sub|/extern][?channel=N]"
		elog "and the camera login in Username and Password is read through a neolink that"
		elog "ZoneMinder starts for it on 127.0.0.1, port ZM_NEOLINK_PORT (8654) plus the"
		elog "monitor Id. Restart zoneminder; nothing else has to be set. ZoneMinder uses"
		elog "${EPREFIX}/usr/bin/neolink when it is there (ZM_PATH_NEOLINK= in a file under"
		elog "/etc/zm/conf.d turns it off). 'zmupdate.pl -f' adds ZM_NEOLINK_PORT to Options"
		elog "if you want to change the port. The neolink service of media-video/neolink is"
		elog "not needed for this."
	fi

	if use go2rtc; then
		elog "USE=go2rtc: start the go2rtc service (media-video/go2rtc) and enable Go2RTC"
		elog "on each monitor. media-video/go2rtc ships the locked-down config of upstream"
		elog "PR #9123: API on loopback with a password (local_auth), allow_paths, exec"
		elog "limited to ffmpeg, RTSP on loopback. go2rtc has no per-stream permissions:"
		elog "serve /go2rtc/api/ws through the web server behind ZoneMinder's go2rtc_auth"
		elog "check, the rest of /go2rtc/ to this host only, as in PR #9123's"
		elog "docs/installationguide/go2rtc.rst (the guide on readthedocs predates it):"
		elog "  https://github.com/ZoneMinder/zoneminder/pull/9123"
		elog "ZM_GO2RTC_PATH in Options > System is the address browsers use, with go2rtc's"
		elog "user and password for zmc: https://go2rtc:<password>@<zm host>/go2rtc/api"
		elog "The password is in /etc/go2rtc/credentials/GO2RTC_API_PASSWORD."
	fi

	if use apiv2-php || use apiv3; then
		elog "API documentation: https://<this host>/zm/api-docs/ (the /zm/api-docs block of the"
		elog "web server example)."
	fi

	if [[ -z "${REPLACING_VERSIONS}" ]]; then
		elog "Fresh installs of zoneminder require a few additional steps. Please read the README.gentoo"
		elog ""
		elog "This package requires access to a Mysql compatible database server"
		elog "ZoneMinder can connect to a remote database if desired"
		optfeature_header "Mysql compatible database server"
		optfeature "Install if you don't already have one" virtual/mysql
	else
		local v
		for v in ${REPLACING_VERSIONS}; do
			if ver_test ${PV} -gt ${v}; then
				elog "You have upgraded zoneminder and may have to upgrade your database now using the 'zmupdate.pl' script."
			fi
		done
	fi

	# Every install and upgrade: optfeature lists only what is missing
	optfeature_header "Optional features/enhancements"
	optfeature "ONVIF event monitoring" dev-perl/SOAP-Lite
	optfeature "PTZ control and ONVIF of cameras over HTTPS" dev-perl/LWP-Protocol-https
	optfeature "PTZ control of AMLink cameras" dev-perl/CryptX
	optfeature "network scan in Add Monitors > Probe (else the ARP table only)" net-analyzer/arp-scan
	optfeature "filter emails with an HTML body (text part)" dev-perl/HTML-Formatter
	optfeature "older email package (if new one isn't working)" dev-perl/MIME-tools
	optfeature "image size in event creation" dev-perl/Image-Info
	optfeature "filter archive to an SFTP server" dev-perl/Net-SFTP-Foreign
	optfeature "filter copy to an Amazon S3 bucket" dev-perl/Net-Amazon-S3 dev-perl/File-Slurp

	# 2026-10-22 PHP2Shell: mod_php reuses a child after a request-startup
	# out-of-memory error; php-fpm's example pool sets pm.max_requests = 1
	if use apache2; then
		elog ""
		elog "With mod_php, set MaxConnectionsPerChild 1 in the prefork section of"
		elog "/etc/apache2/modules.d/00_mpm.conf (see README.gentoo, step 4)"
		elog ""
	fi

	# 2023-06-20 apache2 config no longer installed by default
	# avoid breaking an existing install, advise user to migrate
	if use apache2; then
		if [[ -f "${EROOT}/etc/apache2/vhosts.d/10_zoneminder.conf" ]]; then
			ewarn ""
			ewarn "This ZoneMinder package no longer installs 10_zoneminder.conf under /etc/apache2/vhosts.d"
			ewarn ""
			ewarn "Example apache configs have been placed under /usr/share/doc/${PF}"
			ewarn ""
			ewarn "Your old configuration should be reviewed"
			ewarn "To suppress this message, name your local configuration file something else"
			ewarn ""
		fi
	fi

	# 2022-02-10 The original ebuild omitted ZM_CONFIG_* at build time
	# Check if user needs to migrate configs from /etc to /etc/zm
	local legacy="/etc/zm.conf /etc/conf.d/01-system-paths.conf /etc/conf.d/02-multiserver.conf /etc/conf.d/zmcustom.conf"
	local lf
	local lfwarn=0
	for lf in ${legacy}; do
		if [[ -f "${EROOT}${lf}" ]]; then
			ewarn "Found deprecated ZoneMinder config ${EROOT}${lf}"
			lfwarn=1
		fi
	done
	if [ ${lfwarn} -ne 0 ]; then
		ewarn ""
		ewarn "Gentoo's ebuild previously installed ZoneMinder's configurations directly into /etc"
		ewarn "This conflicts with OpenRC /etc/conf.d as ZoneMinder also has its own conf.d subdirectory"
		ewarn "Your newly compiled ZoneMinder now looks for configurations under /etc/zm"
		ewarn ""
		ewarn "    Please merge your local changes into /etc/zm/conf.d/99-local.conf"
		ewarn "    This includes any user created *.conf files for ZM within /etc/conf.d/"
		ewarn "    Then remove those old files to complete the migration."
		ewarn ""
		elog ""
		elog "Remember to set appropriate permissions on user created files (i.e. /etc/zm/conf.d/*.conf):"
		elog "    chmod 640 local.conf"
		elog "    chown root:${MY_WEB_GROUP} local.conf"
		elog ""
		ewarn ""
		ewarn "ZoneMinder will **NO LONGER FUNCTION UNTIL** these configuration items have been migrated!"
		ewarn "In particular, ensuring the database hostname and credentials are defined within the new locations."
		ewarn ""
	fi
}
