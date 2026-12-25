# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )

inherit cmake flag-o-matic python-any-r1 systemd

# the ggml vendored in ggml/ of this llama.cpp: a release, or for a nightly
# the sci-ml/ggml snapshot of the same tag
GGML_PV=1.3.0_p20261225
TINY_LLAMAS_COMMIT="99dd1a73db5a37100bd4ae633f4cfce6560e1567"

DESCRIPTION="LLM inference in C/C++: llama-server, llama-cli and GGUF tools"
HOMEPAGE="https://github.com/ggml-org/llama.cpp"

if [[ ${PV} == *9999* ]]; then
	inherit git-r3
	EGIT_REPO_URI="https://github.com/ggml-org/llama.cpp.git"
	# web UI of a recent nightly; the live tree may expect a newer one
	LLAMA_BUILD=13714
else
	if [[ ${PV} == *_p* ]]; then
		# a nightly after the release, and the commit its tag points at
		LLAMA_BUILD=13714
		LLAMA_BUILD_COMMIT=26d4e03
		LLAMA_TAG=b${LLAMA_BUILD}
	else
		# from https://github.com/ggml-org/llama.cpp/releases/download/v${PV}/nightly-tag.txt
		LLAMA_BUILD=13368
		LLAMA_BUILD_COMMIT=d05926e
		LLAMA_TAG=v${PV}
	fi
	# same distfile name as in the sci-ml/ggml snapshots
	SRC_URI="https://github.com/ggml-org/llama.cpp/archive/refs/tags/${LLAMA_TAG}.tar.gz
		-> llama.cpp-${LLAMA_TAG}.tar.gz"
	S="${WORKDIR}/llama.cpp-${LLAMA_TAG#v}"
	KEYWORDS="~amd64"
fi

MODEL_STORIES15M_URI="
	https://huggingface.co/ggml-org/tiny-llamas/resolve/${TINY_LLAMAS_COMMIT}/stories15M-q4_0.gguf
		-> ggml-org_models_tinyllamas_stories15M-q4_0-${TINY_LLAMAS_COMMIT}.gguf
"
SRC_URI+="
	https://github.com/ggml-org/llama.cpp/releases/download/b${LLAMA_BUILD}/llama-b${LLAMA_BUILD}-ui.tar.gz
	test? ( ${MODEL_STORIES15M_URI} )
"

LICENSE="MIT"
SLOT="0"
# GPU and RPC backends are ggml's: these flags only require ggml built with them
IUSE="cuda examples opencl +openssl rocm rpc test vulkan"
RESTRICT="!test? ( test )"

# acct-*: src_install chowns the state directory
COMMON_DEPEND="
	acct-group/llama-cpp
	acct-user/llama-cpp
	>=sci-ml/ggml-${GGML_PV}:=[cuda?,opencl?,rocm?,rpc?,vulkan?]
	openssl? ( dev-libs/openssl:= )
"
DEPEND="${COMMON_DEPEND}"
RDEPEND="${COMMON_DEPEND}"
BDEPEND="
	test? ( $(python_gen_any_dep 'dev-python/jinja2[${PYTHON_USEDEP}]') )
"

python_check_deps() {
	python_has_version "dev-python/jinja2[${PYTHON_USEDEP}]"
}

pkg_setup() {
	use test && python-any-r1_pkg_setup
}

src_unpack() {
	[[ ${PV} == *9999* ]] && git-r3_src_unpack
	default
}

src_prepare() {
	cmake_src_prepare

	if [[ ${PV} == *9999* ]]; then
		# master may already vendor a ggml newer than the installed one
		local v
		v=$(sed -n 's/^set(GGML_VERSION_\(MAJOR\|MINOR\|PATCH\) \([0-9]*\))$/\2/p' \
			ggml/CMakeLists.txt | paste -sd.) || die
		einfo "llama.cpp master vendors ggml ${v}"
		has_version ">=sci-ml/ggml-${v}" ||
			die "llama.cpp master needs >=sci-ml/ggml-${v}; bump sci-ml/ggml first"
	fi

	# the prebuilt web UI of the release, where ui-assets.cmake looks first;
	# otherwise it tries a download from Hugging Face at build time
	mv "${WORKDIR}"/llama-b${LLAMA_BUILD} ui/apps/chat/dist || die

	if use test; then
		cp "${DISTDIR}"/ggml-org_models_tinyllamas_stories15M-q4_0-${TINY_LLAMAS_COMMIT}.gguf \
			"${BUILD_DIR}"/stories15M-q4_0.gguf || die
	fi
}

src_configure() {
	# libggml-cuda.so needs libcuda.so.1, which comes with the driver, not
	# the toolkit: a host without nvidia-drivers (binhost, container) fails
	# the link on the driver's symbols, though they resolve at run time
	if has_version -d "sci-ml/ggml[cuda]"; then
		append-ldflags -Wl,--allow-shlib-undefined
	fi

	local mycmakeargs=(
		-DLLAMA_USE_SYSTEM_GGML=ON

		-DLLAMA_BUILD_EXAMPLES=$(usex examples)
		-DLLAMA_BUILD_SERVER=ON
		-DLLAMA_BUILD_TESTS=$(usex test)
		-DLLAMA_TESTS_INSTALL=OFF
		-DLLAMA_TOOLS_INSTALL=ON
		-DLLAMA_OPENSSL=$(usex openssl)

		# no downloads at build time
		-DLLAMA_BUILD_UI=OFF
		-DLLAMA_USE_PREBUILT_UI=OFF
		-DLLAMA_CONNECT=OFF
		-DLLAMA_LLGUIDANCE=OFF

		-DLLAMA_FATAL_WARNINGS=OFF
	)
	if [[ ${PV} != *9999* ]]; then
		# a tarball has no git history: --version and the server's
		# build info come from these (the live checkout has git's)
		mycmakeargs+=(
			-DLLAMA_BUILD_IS_DEV=OFF
			-DLLAMA_BUILD_NUMBER=${LLAMA_BUILD}
			-DLLAMA_BUILD_COMMIT=${LLAMA_BUILD_COMMIT}
		)
	fi
	cmake_src_configure
}

src_test() {
	local CMAKE_SKIP_TESTS=(
		test-download-model  # network
		test-tokenizers-ggml-vocabs # network, clones vocabs from Hugging Face
		test-arg-parser      # network, in its download checks
		test-conversion-fp8  # needs the gguf-py scripts installed
		test-kv-cache-scales # needs the gguf-py scripts installed
	)
	cmake_src_test
}

src_install() {
	cmake_src_install

	dodoc README.md SECURITY.md
	dodoc -r docs
	newdoc tools/server/README.md README-server.md

	newinitd "${FILESDIR}"/llama-server.initd llama-server
	newconfd "${FILESDIR}"/llama-server.confd llama-server
	systemd_dounit "${FILESDIR}"/llama-server.service

	keepdir /var/lib/llama-cpp/models
	fowners -R llama-cpp:llama-cpp /var/lib/llama-cpp
	fperms 0750 /var/lib/llama-cpp
}

pkg_postinst() {
	if [[ -z ${REPLACING_VERSIONS} ]]; then
		elog "llama-server runs as the llama-cpp user, on 127.0.0.1:8080, serving"
		elog "the GGUF models in /var/lib/llama-cpp/models (router mode: one model"
		elog "loads per request's \"model\" field). Settings: /etc/conf.d/llama-server,"
		elog "or for systemd: systemctl edit llama-server."
		elog
		elog "GPU offload is ggml's: build sci-ml/ggml with vulkan, rocm or cuda."
		elog "The service user is in the render and video groups for /dev/dri and /dev/kfd."
	fi
}
