# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# The crates of Cargo.lock, packed by pycargoebuild --write-crate-tarball,
# from oubliette-distfiles: this pins the commit that added the tarball.
DISTFILES_COMMIT="4d32d6ec878f681fec9b4288cbedb65afb04a788"
RUST_MIN_VER="1.95.0"

inherit cargo linux-info shell-completion

DESCRIPTION="Capability-based sandbox for AI agents (Landlock and seccomp on Linux)"
HOMEPAGE="https://nono.sh https://github.com/nolabs-ai/nono"
SRC_URI="
	https://github.com/nolabs-ai/nono/archive/v${PV}.tar.gz -> ${P}.tar.gz
	https://raw.githubusercontent.com/nabbi/oubliette-distfiles/${DISTFILES_COMMIT}/${CATEGORY}/${PN}/${P}-crates.tar.xz
"

LICENSE="Apache-2.0"
# Dependent crate licenses
LICENSE+="
	Apache-2.0 BSD-2 BSD CDLA-Permissive-2.0 ISC MIT MIT-0 MPL-2.0
	Unicode-3.0 ZLIB
"
SLOT="0"
KEYWORDS="~amd64"

DEPEND="app-arch/zstd:="
RDEPEND="${DEPEND}"
# cmake for aws-lc-sys
BDEPEND="dev-build/cmake"

QA_FLAGS_IGNORED="usr/bin/nono"

PATCHES=(
	# the tool sandbox can't find libgcc_s/libstdc++ under /usr/lib/gcc
	"${FILESDIR}"/${P}-ld-so-conf.patch
)

# Landlock is the filesystem boundary; seccomp's user notification lets the
# supervisor broker what Landlock can't express.
CONFIG_CHECK="~SECURITY_LANDLOCK ~SECCOMP ~SECCOMP_FILTER"
ERROR_SECURITY_LANDLOCK="nono needs Landlock, and \"landlock\" in the lsm= list (/sys/kernel/security/lsm)"

pkg_setup() {
	# linux-info's pkg_setup would otherwise replace cargo's
	linux-info_pkg_setup
	rust_pkg_setup
}

src_configure() {
	# system zstd instead of the copy bundled in zstd-sys
	export ZSTD_SYS_USE_PKG_CONFIG=1
	# upstream's release profile strips; leave that to Portage
	export CARGO_PROFILE_RELEASE_STRIP=false
	cargo_src_configure
}

src_compile() {
	cargo_src_compile --package nono-cli
}

src_test() {
	local skip=(
		# run /usr/bin/true, which split-usr systems have as /bin/true only
		exec_strategy::clone_files::tests::tool_gate_with_combined_notifications
		proxy_command::tests::profile_credential_provider_and_route_carry_through
		proxy_runtime::tests::capture_helper_with_interaction_stdin_true_inherits_terminal_stdin
		proxy_runtime::tests::capture_helper_with_stdio_true_receives_null_not_terminal_stdin
		# binds a socket under ${T}, a path longer than sun_path allows
		tool_sandbox::linux::tests::child_chaining_caps_do_not_grant_private_runtime_state
		# passes alone, fails in the full run (shared state between tests)
		migration::tests::install_prompt_omits_legacy_first_time_guidance
	)
	cargo_src_test --package nono-cli -- "${skip[@]/#/--skip=}"
}

src_install() {
	local nono="$(cargo_target_dir)"/nono
	dobin "${nono}"

	"${nono}" completion bash > nono.bash || die
	"${nono}" completion zsh > _nono || die
	"${nono}" completion fish > nono.fish || die
	newbashcomp nono.bash nono
	dozshcomp _nono
	dofishcomp nono.fish

	dodoc README.md CHANGELOG.md
}

pkg_postinst() {
	if ! grep -qw landlock "${EROOT}"/sys/kernel/security/lsm 2>/dev/null; then
		ewarn "Landlock is not active in the running kernel (/sys/kernel/security/lsm)."
		ewarn "Add landlock to the lsm= boot parameter; nono refuses to run without it."
	fi
	elog "nono checks update.nono.sh for new versions once a day, sending an"
	elog "install UUID. Portage updates this package: turn the check off with"
	elog "NONO_NO_UPDATE_CHECK=1 or [updates] check = false in ~/.config/nono/config.toml."
}
