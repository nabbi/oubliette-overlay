# sci-ml: ggml, llama-cpp, ollama

`sci-ml/llama-cpp` and `sci-ml/ollama` build on the system `sci-ml/ggml`
(`LLAMA_USE_SYSTEM_GGML=ON`) instead of each vendoring its own copy, so the
GPU backends are compiled once. GPU support is chosen on ggml: the `cuda`,
`rocm`, `vulkan`, `opencl` and `rpc` flags of the other two only require ggml
to be built with them.

ggml is built with `GGML_BACKEND_DL=OFF`: backends are linked libraries, not
plugins loaded at run time. Everything below follows from that layout.

## sci-ml/ggml

Differences from ::gentoo's ebuild:

- `_pYYYYMMDD` versions are the release with the `ggml/` of a llama.cpp nightly
  copied over it, as upstream's sync does: the ggml repo only moves at
  releases, llama.cpp's copy daily.
- `1.3.0_p20261225-r1` carries `gallocr-leaf-realloc.patch`: the graph
  allocator checked the sizes of nodes but not of leafs before reusing a
  reservation, and llama-server aborted in `ggml_gallocr_init_tensor` when
  two slots read prompts at once with a separate MTP draft file. Not
  upstream yet; drop it once a snapshot has the fix.
- `USE=opencl` passes `-DGGML_OPENCL`; ::gentoo never did, so the backend was
  not built. No Adreno binary kernel download at build time.
- `USE=rpc` for the RPC backend.
- `GGML_LLAMAFILE=ON` (CPU sgemm) and `GGML_CUDA_GRAPHS` with cuda, as
  llama.cpp sets for its bundled ggml.
- vulkan: since 1.3.0 ggml-vulkan compiles its shaders at run time with a
  Shaderc it builds and links in itself, not `glslc` at build time. CMake
  would fetch Shaderc, glslang, SPIRV-Tools and SPIRV-Headers at configure
  time; the ebuild has them in `SRC_URI` at the revisions of
  `src/ggml-vulkan/cmake/shaderc/sources.json`, laid out as a Shaderc
  checkout for `GGML_VULKAN_SHADERC_SOURCE_DIR`. **On a bump, copy the
  commits from that file.** 1.2.0 needed `dev-util/spirv-headers` and
  `media-libs/shaderc` instead.
- ROCm minimum is 6.3.

### cuda

- **Set `CUDAARCHS`** in make.conf to the GPU's compute capability, e.g.
  `CUDAARCHS="89"` for RTX 40xx. ggml-cuda sets `CMAKE_CUDA_ARCHITECTURES` to
  its own list (75-virtual through 121a-real) before CMake reads `CUDAARCHS`;
  the ebuild passes it through. Unset, every arch is compiled and the build
  takes many times longer.
- `GGML_CUDA_NCCL=OFF`: upstream defaults it on and links NCCL whenever
  `find_package` finds it.
- `libggml-cuda.so` needs `libcuda.so.1` (upstream links `CUDA::cuda_driver`
  unless `GGML_CUDA_NO_VMM`). That library comes with
  `x11-drivers/nvidia-drivers`, not the toolkit, and ggml does not depend on
  the driver, so a binhost or container can build without it. See the link
  note under llama-cpp.

## sci-ml/llama-cpp

Started from GURU's ebuild. Differences:

- The release's prebuilt web UI goes to `ui/apps/chat/dist`, where 1.1.1,
  1.2.0 and b13714 look for it. No downloads at build time: no UI fetch from
  Hugging Face, no llama-connect.
- `LLAMA_BUILD_NUMBER` and `LLAMA_BUILD_COMMIT` are set, so `--version` reports
  the release build; `-DBUILD_NUMBER` is shadowed by `build-info.cmake`.
- `_pYYYYMMDD` versions are nightlies after that release, for a model it lacks:
  set `LLAMA_BUILD` and `LLAMA_BUILD_COMMIT` to the `b*` tag and its commit.
  Bump `sci-ml/ggml` to a snapshot of the same tag (`LLAMA_TAG`) first and
  point `GGML_PV` at it.
- 9999 dies in `src_prepare` when master vendors a newer ggml than the one
  installed. Bump `sci-ml/ggml` first.
- **Linking without the NVIDIA driver:** with `ggml[cuda]`, linking the tools
  needs `libcuda.so.1` to resolve the `cu*` symbols of `libggml-cuda.so`. On a
  host without `nvidia-drivers` the link fails:

  ```
  ld: warning: libcuda.so.1, needed by /usr/lib64/libggml-cuda.so, not found
  ld: /usr/lib64/libggml-cuda.so: undefined reference to `cuMemRelease'
  ```

  The ebuild links with `-Wl,--allow-shlib-undefined` when `ggml[cuda]` is
  installed; the symbols resolve at run time from the driver. The warning
  stays in the build log and is harmless. `llama-server` still needs the
  driver to start.

### llama-server service

- Runs as `llama-cpp` on `127.0.0.1:8080`, router mode over the GGUF models in
  `/var/lib/llama-cpp/models`. Settings: `/etc/conf.d/llama-server`, or
  `systemctl edit llama-server`.
- The user is in `render` and `video` for `/dev/dri`, `/dev/kfd` and the
  NVIDIA nodes.
- **systemd and NVIDIA:** libcuda creates `/dev/nvidia-uvm` by running the
  setuid `nvidia-modprobe`, which `NoNewPrivileges=yes` blocks. If nothing has
  used CUDA since boot, CUDA init fails. The unit runs
  `ExecStartPre=-+/usr/bin/nvidia-modprobe -u -c 0` as root first, skipped on
  hosts without it. OpenRC is unaffected.

## sci-ml/ollama

Kept for what ::gentoo's ebuild (0.40.26, also on system ggml) does not have:

- `USE=rocm` and `USE=vulkan`, which require `sci-ml/ggml` built with that
  backend. Without them ollama installs on a CPU-only ggml with no warning.
- The CUDA link fix for hosts without `nvidia-drivers`, below.
- A 9999 ebuild, which follows `LLAMA_CPP_VERSION` on ollama's main.
- GPU setup notes in `pkg_postinst` and `/etc/conf.d/ollama`.

Drop the package if ::gentoo gains the USE flags and the link fix.

Build and setup notes:

- `ollama-0.31.1-ggml.patch` stops ollama's server CMake from installing its
  own copies of the ggml libraries; `src_install` symlinks the system ones
  into `/usr/lib/ollama` instead.
- The `ollama` user needs `render` (and `video`, plus `kfd` for ROCm) for GPU
  access; `acct-user/ollama` adds none of them.
- Vulkan is on by default with `ggml[vulkan]`; `OLLAMA_VULKAN=0` turns it off.
  Without `cap_perfmon` ollama cannot read free VRAM and guesses model sizes.
- AMD APUs with shared memory (Ryzen AI Max, gfx1151): raise the ttm limit on
  the kernel command line for large models, e.g. `ttm.pages_limit=41943040`
  (160 GiB in 4 KiB pages). For ROCm set `AMDGPU_TARGETS="gfx1151"` on ggml.
- Links with `-Wl,--allow-shlib-undefined` when `ggml[cuda]` is installed,
  as llama-cpp does; ::gentoo's ollama-0.40.26 lacks this and fails to
  link on hosts without `nvidia-drivers`.
- A version bump starts from the release's `LLAMA_CPP_VERSION` (the
  `LLAMA_CPP_tag`). The ggml that llama.cpp tag vendors must not be newer
  than `sci-ml/ggml`: 0.40.26 pins b13665, which vendors ggml 1.3.0.
