# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{13..14} )

inherit distutils-r1

DESCRIPTION="ZoneMinder API client, logger and object detection library"
HOMEPAGE="
	https://github.com/ZoneMinder/pyzmNg
	https://pyzmng.readthedocs.io/en/latest/
"
SRC_URI="https://github.com/ZoneMinder/pyzmNg/archive/v${PV}.tar.gz -> ${P}.gh.tar.gz"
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
RDEPEND="
	>=dev-python/pydantic-2.0.0[${PYTHON_USEDEP}]
	>=dev-python/requests-2.18.4[${PYTHON_USEDEP}]
	ml? ( ${ML_DEPEND} )
	serve? ( ${SERVE_DEPEND} )
"
BDEPEND="
	test? (
		${ML_DEPEND}
		${SERVE_DEPEND}
		dev-python/httpx2[${PYTHON_USEDEP}]
	)
"

PATCHES=(
	"${FILESDIR}/${P}-yolo26-one-path.patch"
	"${FILESDIR}/${P}-opencv5-gpu-report.patch"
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

pkg_postinst() {
	use ml || return
	elog "Object detection needs a model, which this package does not install."
	elog "With OpenCV 5, use ONNX models (YOLO11, YOLO26): it no longer reads"
	elog "Darknet (YOLOv3/v4 .cfg and .weights), which needs OpenCV 4."
	elog "GPU detection needs media-libs/opencv[cuda,cudnn]."
}
