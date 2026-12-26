# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{13..14} )

inherit distutils-r1 systemd

# The YOLO26 patch is too large for files/ and lives in
# https://github.com/nabbi/oubliette-distfiles, pinned here by commit.
DISTFILES_COMMIT="e1cc6188a5d481f5fa4e8146f6479480e27bc53a"

DESCRIPTION="ZoneMinder API client, logger and object detection library"
HOMEPAGE="
	https://github.com/ZoneMinder/pyzmNg
	https://pyzmng.readthedocs.io/en/latest/
"
SRC_URI="
	https://github.com/ZoneMinder/pyzmNg/archive/v${PV}.tar.gz -> ${P}.gh.tar.gz
	https://raw.githubusercontent.com/nabbi/oubliette-distfiles/${DISTFILES_COMMIT}/${CATEGORY}/${PN}/yolo26-one-path.patch
		-> ${P}-yolo26-one-path.patch
"
S="${WORKDIR}/pyzmNg-${PV}"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~amd64"
IUSE="+ml serve"
REQUIRED_USE="serve? ( ml )"

# ml is upstream's [ml] extra less imutils, which only the dlib face trainer
# (pyzm.ml.face_train_dlib) imports. No version limit on opencv: 4.x and 5.x
# both work, see pkg_postinst.
ML_DEPEND="
	>=dev-python/numpy-1.13.3[${PYTHON_USEDEP}]
	dev-python/pillow[${PYTHON_USEDEP}]
	>=dev-python/portalocker-2.3.0[${PYTHON_USEDEP}]
	>=dev-python/pymysql-1.0[${PYTHON_USEDEP}]
	<dev-python/pymysql-2[${PYTHON_USEDEP}]
	>=dev-python/shapely-1.7.0[${PYTHON_USEDEP}]
	media-libs/opencv[contribdnn,jpeg,png,python,${PYTHON_USEDEP}]
	>=sci-ml/onnx-1.12.0[${PYTHON_USEDEP}]
"
# python -m pyzm.serve, a detection server that keeps the model loaded
SERVE_DEPEND="
	dev-python/fastapi[${PYTHON_USEDEP}]
	dev-python/pyjwt[${PYTHON_USEDEP}]
	dev-python/python-multipart[${PYTHON_USEDEP}]
	dev-python/pyyaml[${PYTHON_USEDEP}]
	dev-python/uvicorn[${PYTHON_USEDEP}]
"
# the config file belongs to group pyzm
DEPEND="serve? ( acct-group/pyzm )"
RDEPEND="
	>=dev-python/pydantic-2.0.0[${PYTHON_USEDEP}]
	>=dev-python/requests-2.18.4[${PYTHON_USEDEP}]
	ml? ( ${ML_DEPEND} )
	serve? (
		acct-group/pyzm
		acct-user/pyzm
		${SERVE_DEPEND}
	)
"
BDEPEND="
	test? (
		${ML_DEPEND}
		${SERVE_DEPEND}
		dev-python/httpx2[${PYTHON_USEDEP}]
	)
"

PATCHES=(
	"${DISTDIR}/${P}-yolo26-one-path.patch"
	"${FILESDIR}/${P}-opencv5-gpu-report.patch"
	"${FILESDIR}/${P}-quoted-zm-conf.patch"
)

EPYTEST_PLUGINS=()
EPYTEST_IGNORE=(
	# need model files, or a running ZoneMinder
	tests/test_ml_e2e
	tests/test_zm_e2e
	# check the git repository and the release script, not the library
	tests/test_instruction_gate.py
	tests/test_release_script.py
	# the training UI needs streamlit, which is not packaged
	tests/test_train/test_app_review.py
	tests/test_train/test_local_import.py
)
distutils_enable_tests pytest

python_install() {
	distutils-r1_python_install
	use serve || return

	# upstream has no command for it. The services need one, as python -m takes
	# the system's default Python, which may not be one pyzm is built for.
	cat > "${T}"/pyzm-serve <<-EOF || die
		#!/usr/bin/env python3
		from pyzm.serve.__main__ import main

		if __name__ == "__main__":
		    main()
	EOF
	python_doscript "${T}"/pyzm-serve
}

python_install_all() {
	distutils-r1_python_install_all
	use serve || return

	insinto /etc/zm
	doins "${FILESDIR}"/pyzm-serve.yml
	# it can hold a password
	fowners root:pyzm /etc/zm/pyzm-serve.yml
	fperms 0640 /etc/zm/pyzm-serve.yml

	newinitd "${FILESDIR}"/pyzm-serve.initd pyzm-serve
	newconfd "${FILESDIR}"/pyzm-serve.confd pyzm-serve
	systemd_dounit "${FILESDIR}"/pyzm-serve.service
}

pkg_postinst() {
	use ml || return
	elog "Object detection needs a model, which this package does not install."
	elog "With OpenCV 5, use ONNX models (YOLO11, YOLO26): it no longer reads"
	elog "Darknet (YOLOv3/v4 .cfg and .weights), which needs OpenCV 4."
	elog "GPU detection needs media-libs/opencv[cuda,cudnn]."
	use serve || return
	elog
	elog "The detection server is the pyzm-serve service. Set its models and address in"
	elog "${EROOT}/etc/zm/pyzm-serve.yml, then point ml_gateway in the client's"
	elog "objectconfig.yml to it."
}
