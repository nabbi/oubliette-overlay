# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CRATES=""
RUST_MIN_VER="1.95.0"

inherit craft-app

DESCRIPTION="PdfCraft: PDF reader and editor written in pure Rust"

# Scan & OCR models, the [[fetched]] entries of ATTRIBUTION.toml that
# `cargo xtask models` downloads for packaging/linux/package.sh. ocrs-models
# publishes them under fixed names: the Manifest pins the same files as
# ATTRIBUTION.toml's sha256.
OCRS_MODELS="https://ocrs-models.s3-accelerate.amazonaws.com"
SRC_URI="
	${OCRS_MODELS}/text-detection.onnx -> ocrs-text-detection.onnx
	${OCRS_MODELS}/text-recognition.onnx -> ocrs-text-recognition.onnx
"

# the OCR models; then crate licenses beyond the eclass's, 2026-12-08
LICENSE+=" CC-BY-SA-4.0 BSD-2 CDLA-Permissive-2.0 IJG"

src_install() {
	craft-app_src_install

	# where the OCR looks next to /usr/bin (crates/ocr, linux-deb-rpm)
	insinto /usr/share/pdfcraft/models
	newins "${DISTDIR}"/ocrs-text-detection.onnx text-detection.onnx
	newins "${DISTDIR}"/ocrs-text-recognition.onnx text-recognition.onnx
}
