# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{13..14} )

inherit distutils-r1

MY_P="zmeventnotificationNg-${PV}"

DESCRIPTION="ZoneMinder object detection hook (zm_detect.py, without the event server daemon)"
HOMEPAGE="
	https://github.com/ZoneMinder/zmeventnotificationNg
	https://zmeventnotificationng.readthedocs.io/en/latest/
"
SRC_URI="https://github.com/ZoneMinder/zmeventnotificationNg/archive/v${PV}.tar.gz -> ${P}.gh.tar.gz"
S="${WORKDIR}/${MY_P}/hook"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~amd64"
# the web server ZoneMinder runs as, as in www-misc/zoneminder
IUSE_WEB_SERVER="apache2 nginx"
IUSE="+${IUSE_WEB_SERVER}"
REQUIRED_USE="^^ ( ${IUSE_WEB_SERVER} )"

# setup.py also lists scikit-learn, imutils (dlib face training), configupdater
# and ruamel-yaml (install.sh's config tools); zm_detect.py imports none of them.
RDEPEND="
	>=dev-python/pyzm-2.5.12[ml,${PYTHON_USEDEP}]
	dev-python/numpy[${PYTHON_USEDEP}]
	dev-python/pyyaml[${PYTHON_USEDEP}]
	dev-python/requests[${PYTHON_USEDEP}]
	>=www-misc/zoneminder-1.38.1[apache2?,nginx?]
"
BDEPEND="
	test? (
		>=dev-python/pyzm-2.5.12[ml,${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		dev-python/requests[${PYTHON_USEDEP}]
	)
"

PATCHES=(
	"${FILESDIR}/${P}-onnx-label-names.patch"
)

EPYTEST_PLUGINS=()
EPYTEST_IGNORE=( tests/test_e2e )
distutils_enable_tests pytest

src_prepare() {
	# Object detection only, with a YOLO26 model. Face recognition and licence
	# plates need packages and keys this package does not bring.
	sed -i \
		-e 's/model_sequence: "object,face,alpr"/model_sequence: "object"/' \
		-e 's:ultralytics/yolo11n\.onnx:ultralytics/yolo26n.onnx:' \
		objectconfig.example.yml || die
	grep -q '^      model_sequence: "object"$' objectconfig.example.yml || die
	grep -q 'ultralytics/yolo26n\.onnx"' objectconfig.example.yml || die
	distutils-r1_src_prepare
}

python_install() {
	distutils-r1_python_install
	python_doscript zm_detect.py
}

python_install_all() {
	distutils-r1_python_install_all

	insinto /etc/zm
	newins objectconfig.example.yml objectconfig.yml
	newins ../secrets.example.yml secrets.yml

	keepdir /var/lib/zmeventnotification/{images,misc,models/ultralytics}
}

# fowners needs the web server's user, which only a runtime dependency brings
pkg_postinst() {
	local user=apache f v
	use nginx && user=nginx
	user=${ZM_WEBSRV_USER:-${user}}
	local group=${ZM_WEBSRV_GROUP:-${user}}

	chown "${user}:${group}" "${EROOT}"/var/lib/zmeventnotification{,/images,/misc} || die
	for f in objectconfig.yml secrets.yml; do
		chown "root:${group}" "${EROOT}/etc/zm/${f}" || die
		chmod 0640 "${EROOT}/etc/zm/${f}" || die
	done

	elog "1. Put a model in ${EROOT}/var/lib/zmeventnotification/models/ultralytics, e.g."
	elog "   https://github.com/pliablepixels/zmes_ai_assets/raw/master/models/ultralytics/yolo26n.onnx"
	elog "2. Set the portal, user and password in ${EROOT}/etc/zm/secrets.yml"
	elog "3. Set a monitor's Recording > Event Start Command to"
	elog "   /usr/bin/zm_detect.py -c /etc/zm/objectconfig.yml -e %EID% -m %MID% -r \"%EC%\" -n"

	for v in ${REPLACING_VERSIONS}; do
		if ver_test "${v}" -lt 7.0.42-r1; then
			elog
			elog "The default object pattern dropped motorcycles. Merge the new pattern into"
			elog "${EROOT}/etc/zm/objectconfig.yml (dispatch-conf or etc-update)."
			break
		fi
	done
}
