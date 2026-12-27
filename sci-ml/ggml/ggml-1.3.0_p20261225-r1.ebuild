# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )
ROCM_VERSION=7.2  # controls AMDGPU_TARGETS
ROCM_MIN_VERSION=6.3  # src/ggml-hip/CMakeLists.txt

# ggml is developed in llama.cpp's tree and synced to its own repo at releases.
# As that sync does: the release, with the nightly's ggml/ copied over it.
MY_PV=${PV%_p*}
LLAMA_TAG=b13714

inherit cmake cuda flag-o-matic python-any-r1 rocm toolchain-funcs

# ggml-vulkan builds its own Shaderc and links it in, to compile the shaders
# at run time. These are the revisions src/ggml-vulkan/cmake/shaderc/sources.json
# pins; CMake would fetch them at configure time.
SHADERC_COMMIT="b64fd42c4a2a9d501c47aca5d3571f7673a5e9cc"
GLSLANG_COMMIT="e1b562a8bed273a02f30b59b66a5d499793cede5"
SPIRV_TOOLS_COMMIT="ef96ed763b43b59b33b31b362f09a02b729fa1c9"
SPIRV_HEADERS_COMMIT="04fd3caa1e8267e4d95c806cad901181728e1006"

DESCRIPTION="Tensor library for machine learning"
HOMEPAGE="https://ggml.ai/"
SRC_URI="https://github.com/ggml-org/${PN}/archive/refs/tags/v${MY_PV}.tar.gz
		-> ${PN}-${MY_PV}.tar.gz
	https://github.com/ggml-org/llama.cpp/archive/refs/tags/${LLAMA_TAG}.tar.gz
		-> llama.cpp-${LLAMA_TAG}.tar.gz
	vulkan? (
		https://github.com/google/shaderc/archive/${SHADERC_COMMIT}.tar.gz
			-> shaderc-${SHADERC_COMMIT}.tar.gz
		https://github.com/KhronosGroup/glslang/archive/${GLSLANG_COMMIT}.tar.gz
			-> glslang-${GLSLANG_COMMIT}.tar.gz
		https://github.com/KhronosGroup/SPIRV-Tools/archive/${SPIRV_TOOLS_COMMIT}.tar.gz
			-> SPIRV-Tools-${SPIRV_TOOLS_COMMIT}.tar.gz
		https://github.com/KhronosGroup/SPIRV-Headers/archive/${SPIRV_HEADERS_COMMIT}.tar.gz
			-> SPIRV-Headers-${SPIRV_HEADERS_COMMIT}.tar.gz
	)"

S="${WORKDIR}/${PN}-${MY_PV}"

# vulkan: Shaderc, SPIRV-Tools Apache-2.0; glslang BSD; SPIRV-Headers MIT
LICENSE="MIT vulkan? ( Apache-2.0 BSD )"
SLOT="0/${PV}"
KEYWORDS="~amd64 ~arm64"

X86_CPU_FLAGS=(
	amx_bf16
	amx_int8
	amx_tile
	avx
	avx_vnni
	avx2
	avx512_bf16
	avx512bw
	avx512f
	avx512vbmi
	avx512_vnni
	bmi2
	fma3
	f16c
	sse4_2
)
CPU_FLAGS=( "${X86_CPU_FLAGS[@]/#/cpu_flags_x86_}" )
IUSE="blas flexiblas ${CPU_FLAGS[*]} cuda opencl openmp rocm rpc test vulkan"

REQUIRED_USE="rocm? ( ${ROCM_REQUIRED_USE} )"

unset X86_CPU_FLAGS CPU_FLAGS

RESTRICT="!test? ( test )"

# Should be >=sci-libs/hipBLAS-${ROCM_VERSION}[${ROCM_USEDEP}]
# But pkgcheck can't elaborate that
RDEPEND="
	blas? ( virtual/cblas[flexiblas=] )
	cuda? (
		dev-util/nvidia-cuda-toolkit:=
	)
	opencl? (
		dev-libs/opencl-icd-loader
	)
	vulkan? ( media-libs/vulkan-loader )
	rocm? (
		>=dev-util/hip-${ROCM_MIN_VERSION}:=
		>=sci-libs/hipBLAS-${ROCM_MIN_VERSION}:=
		>=sci-libs/rocBLAS-${ROCM_MIN_VERSION}:=
	)
"
DEPEND="${RDEPEND}
	opencl? ( dev-util/opencl-headers )
	vulkan? ( dev-util/vulkan-headers )
"
# vulkan: Shaderc's build runs Python
BDEPEND="
	opencl? ( ${PYTHON_DEPS} )
	vulkan? ( ${PYTHON_DEPS} )
"

DOCS=( AUTHORS CONTRIBUTING.md docs/gguf.md README.md )

# applied to the nightly's ggml/, which src_prepare moves in first
PATCHES=(
	"${FILESDIR}"/${P}-gallocr-leaf-realloc.patch
)

pkg_pretend() {
	[[ ${MERGE_TYPE} != binary ]] && use openmp && tc-check-openmp
}

pkg_setup() {
	if use opencl || use vulkan; then
		python-any-r1_pkg_setup
	fi

	[[ ${MERGE_TYPE} != binary ]] && use openmp && tc-check-openmp
}

src_prepare() {
	local f
	for f in CMakeLists.txt cmake include src; do
		rm -r "${f}" || die
		mv "${WORKDIR}/llama.cpp-${LLAMA_TAG}/ggml/${f}" . || die
	done

	cmake_src_prepare

	if use cuda; then
		cuda_src_prepare
		filter-lto #bug 983121
	fi

	if use vulkan; then
		# the layout of a Shaderc checkout after utils/git-sync-deps
		local tp="${WORKDIR}/shaderc-${SHADERC_COMMIT}/third_party"
		mkdir -p "${tp}" || die
		mv "${WORKDIR}/glslang-${GLSLANG_COMMIT}" "${tp}/glslang" || die
		mv "${WORKDIR}/SPIRV-Tools-${SPIRV_TOOLS_COMMIT}" "${tp}/spirv-tools" || die
		mv "${WORKDIR}/SPIRV-Headers-${SPIRV_HEADERS_COMMIT}" "${tp}/spirv-headers" || die
	fi
}

src_configure() {
	local mycmakeargs=(
		-DGGML_BACKEND_DL=OFF
		-DGGML_BUILD_EXAMPLES=OFF
		-DGGML_NATIVE=OFF
		-DGGML_LTO=OFF # only adds flags
		-DGGML_CCACHE=OFF
		# llama.cpp turns these on for its bundled ggml; standalone they default off
		-DGGML_LLAMAFILE=ON
		-DGGML_CUDA_GRAPHS=$(usex cuda)

		# CPU Flags
		-DGGML_AMX_BF16=$(usex cpu_flags_x86_amx_bf16)
		-DGGML_AMX_INT8=$(usex cpu_flags_x86_amx_int8)
		-DGGML_AMX_TILE=$(usex cpu_flags_x86_amx_tile)
		-DGGML_AVX=$(usex cpu_flags_x86_avx)
		-DGGML_AVX_VNNI=$(usex cpu_flags_x86_avx_vnni)
		-DGGML_AVX2=$(usex cpu_flags_x86_avx2)
		-DGGML_AVX512_BF16=$(usex cpu_flags_x86_avx512_bf16)
		-DGGML_AVX512_VBMI=$(usex cpu_flags_x86_avx512vbmi)
		-DGGML_AVX512_VNNI=$(usex cpu_flags_x86_avx512_vnni)
		-DGGML_BMI2=$(usex cpu_flags_x86_bmi2)
		-DGGML_FMA=$(usex cpu_flags_x86_fma3)
		-DGGML_F16C=$(usex cpu_flags_x86_f16c)
		-DGGML_SSE42=$(usex cpu_flags_x86_sse4_2)

		-DGGML_BLAS=$(usex blas)
		-DGGML_CUDA=$(usex cuda)
		-DGGML_HIP=$(usex rocm)
		-DGGML_OPENCL=$(usex opencl)
		-DGGML_OPENMP=$(usex openmp)
		-DGGML_RPC=$(usex rpc)
		-DGGML_VULKAN=$(usex vulkan)

		-DGGML_BUILD_TESTS=$(usex test)
	)

	# Enable AVX512 if ANY of the avx512 flags are present
	if use cpu_flags_x86_avx512f || use cpu_flags_x86_avx512bw; then
		mycmakeargs+=( -DGGML_AVX512=ON )
	else
		mycmakeargs+=( -DGGML_AVX512=OFF )
	fi

	if use blas; then
		if use flexiblas; then
			mycmakeargs+=( -DGGML_BLAS_VENDOR=FlexiBLAS )
		else
			mycmakeargs+=(
				-DGGML_BLAS_VENDOR=Generic
				# https://cmake.org/cmake/help/latest/module/FindBLAS.html
				-DBLA_PREFER_PKGCONFIG=ON
				-DBLA_PKGCONFIG_BLAS=cblas
			)
		fi
	fi

	if use opencl; then
		# the Adreno binary kernel library is a download at build time
		mycmakeargs+=(
			-DGGML_OPENCL_USE_ADRENO_BIN_KERNELS=OFF
			-DGGML_OPENCL_ADRENO_BIN_KERNELS_FETCH=OFF
		)
	fi

	if use vulkan; then
		# instead of fetching Shaderc and its dependencies at configure time
		mycmakeargs+=(
			-DGGML_VULKAN_SHADERC_SOURCE_DIR="${WORKDIR}/shaderc-${SHADERC_COMMIT}"
		)
	fi

	if use cuda; then
		cuda_add_sandbox -w
		addpredict "/dev/char/"
		cuda_sanitize
		mycmakeargs+=(
			-DCMAKE_CUDA_FLAGS="${NVCCFLAGS}"
			# found and linked when present, automagic
			-DGGML_CUDA_NCCL=OFF
		)
		# ggml-cuda picks its own arch list before CMake reads CUDAARCHS
		if [[ -n ${CUDAARCHS} ]]; then
			mycmakeargs+=( -DCMAKE_CUDA_ARCHITECTURES="${CUDAARCHS}" )
		else
			einfo "CUDAARCHS is unset: building ggml-cuda for every arch from"
			einfo "Turing up. Set it in make.conf to the GPU's compute capability,"
			einfo "e.g. CUDAARCHS=\"89\" for RTX 40xx, for a much shorter build."
		fi
	fi

	if use rocm; then
		# Changing compiler with rocm_use_{hipcc,clang} is not necessary
		# Pass HIP compatible flags using dedicated CMake variables
		mycmakeargs+=(
			-DGPU_TARGETS=$(get_amdgpu_flags)
			-DCMAKE_HIP_FLAGS="$(test-flags-HIPCXX ${CXXFLAGS})"
			# cmake.eclass clears per-build-type flags for C/CXX only; drop CMake's "-O2 -g -DNDEBUG" for HIP
			-DCMAKE_HIP_FLAGS_${CMAKE_BUILD_TYPE^^}=
		)
	fi

	cmake_src_configure
}

src_test() {
	local CMAKE_SKIP_TESTS=()
	if use rocm; then
		check_amdgpu
		if use amdgpu_targets_gfx1031; then  # raise CUDA errors
			CMAKE_SKIP_TESTS+=(
				test-backend-ops
				test-opt
			)
		fi
	fi
	cmake_src_test
}
