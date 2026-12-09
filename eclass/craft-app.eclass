# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# @ECLASS: craft-app.eclass
# @MAINTAINER:
# nic@boet.cc
# @SUPPORTED_EAPIS: 8
# @PROVIDES: cargo
# @BLURB: live builds of storytold's Craft apps (PhotoCraft, PdfCraft, ...)
# @DESCRIPTION:
# The Craft apps (github.com/storytold/<app>) share one layout: a cargo
# workspace with the egui desktop app and its command line <app>-cli,
# packaging/linux/ai.storyteller.<app>.{desktop,mime.xml,metainfo.xml.in} and
# assets/app-icon/hicolor. This eclass builds main's head the way
# packaging/linux/package.sh does for a stable release, including the CLI's
# man pages and shell completions when the app has a man-and-completions
# example.
#
# Two optional build inputs are checked out at the commits upstream's release
# builds use, and embedded with CRAFT_*_REQUIRED=1 so a bad checkout fails
# instead of quietly dropping them:
#  - craft-i18n (translations), at the commit in craft-i18n.rev, when the app
#    has one; without it the interface is English only
#  - craft-fonts (UI fonts), at the craft-fonts-ref of .github/workflows
#
# The workspace version, which the apps' --version, About box and update check
# all read (CARGO_PKG_VERSION), gets +<short sha>-gentoo appended, as the
# overlay's other live ebuilds append the git head. That is semver build
# metadata: path dependencies' "X.Y.Z" requirements still match it, and
# craft-update's comparisons ignore it.
#
# Self-update needs no patch: craft-update leaves a /usr/bin/<app> alone when
# no dpkg, rpm or pacman database claims it. The check for a new release at
# start does run, so it is turned off (see CRAFT_UPDATE_CHECK); Help > Check
# for Updates still works.

case ${EAPI} in
	8) ;;
	*) die "${ECLASS}: EAPI ${EAPI:-0} not supported" ;;
esac

if [[ -z ${_CRAFT_APP_ECLASS} ]]; then
_CRAFT_APP_ECLASS=1

# @ECLASS_VARIABLE: CRAFT_APP
# @PRE_INHERIT
# @DESCRIPTION:
# The app's repository and binary name under github.com/storytold.
: "${CRAFT_APP:=${PN}}"

# @ECLASS_VARIABLE: CRAFT_APP_ID
# @DESCRIPTION:
# The desktop, MIME, metainfo and icon id.
: "${CRAFT_APP_ID:=ai.storyteller.${CRAFT_APP}}"

# @ECLASS_VARIABLE: CRAFT_PACKAGES
# @DESCRIPTION:
# Cargo packages to build, each installed as /usr/bin/<package>. Defaults to
# the app and its CLI.
if [[ ! -v CRAFT_PACKAGES ]]; then
	CRAFT_PACKAGES=( "${CRAFT_APP}" "${CRAFT_APP}-cli" )
fi

# @ECLASS_VARIABLE: CRAFT_FEATURES
# @DEFAULT_UNSET
# @DESCRIPTION:
# Cargo features to build with, as package.sh passes them.

# @ECLASS_VARIABLE: CRAFT_UPDATE_CHECK
# @DESCRIPTION:
# How the check for a new release at start is turned off:
#  - shared: the default, for the apps whose ui-egui crate has the shared
#    set_startup_update_check(&mut self, on: bool); it is made to store false
#  - custom: the ebuild's src_prepare turns it off itself
#  - none: the app only checks when asked to
: "${CRAFT_UPDATE_CHECK:=shared}"

inherit cargo desktop git-r3 shell-completion xdg

HOMEPAGE="
	https://getartcraft.com/apps/${CRAFT_APP}
	https://github.com/storytold/${CRAFT_APP}
"
# @ECLASS_VARIABLE: EGIT_REPO_URI
# @DESCRIPTION:
# git-r3's repository, set here to github.com/storytold/${CRAFT_APP}.
EGIT_REPO_URI="https://github.com/storytold/${CRAFT_APP}.git"

# The app; craft-fonts' faces are OFL-1.1 or Apache-2.0, craft-i18n is
# Apache-2.0. Then the crate licenses every app has (2026-12-09); the ebuild
# adds the rest.
LICENSE="
	|| ( MIT Apache-2.0 ) Apache-2.0 OFL-1.1
	BSD ISC MIT MPL-2.0 Unicode-3.0 ZLIB
"
SLOT="0"

# The binaries link libc alone: egui/winit/glutin dlopen the rest (strings
# in pdfcraft, 2026-12-08). Apps that play sound add alsa-lib, which alsa-sys
# links.
RDEPEND="
	dev-libs/wayland
	media-libs/fontconfig
	media-libs/libglvnd
	sys-apps/dbus
	x11-libs/libX11
	x11-libs/libXcursor
	x11-libs/libXi
	x11-libs/libXrender
	x11-libs/libxkbcommon[X]
"
BDEPEND="virtual/pkgconfig"

# @FUNCTION: craft-app_replace
# @USAGE: <file> <old> <new>
# @DESCRIPTION:
# Replaces the one occurrence of the literal text <old> in <file> with <new>,
# and dies when <old> is missing or occurs more than once: upstream moves fast,
# and a patch that quietly stops applying is worse than a failed build.
craft-app_replace() {
	local file=${1} old=${2} new=${3} text
	text=$(<"${file}") || die
	[[ ${text} == *"${old}"* ]] || die "${file}: no '${old}' (upstream changed it)"
	[[ ${text} == *"${old}"*"${old}"* ]] && die "${file}: '${old}' occurs more than once"
	printf '%s\n' "${text/"${old}"/"${new}"}" > "${file}" || die
}

# @FUNCTION: _craft-app_fetch_input
# @INTERNAL
# @USAGE: <repo> <commit>
# @DESCRIPTION:
# Checks storytold/<repo> out at <commit> into ${WORKDIR}/<repo>.
_craft-app_fetch_input() {
	local repo=${1} commit=${2}
	[[ ${commit} =~ ^[0-9a-f]{40}$ ]] || die "${repo}: not a commit id: '${commit}'"
	local uri="https://github.com/storytold/${repo}.git"
	git-r3_fetch "${uri}" "${commit}" "${CATEGORY}/${PN}/${repo}"
	git-r3_checkout "${uri}" "${WORKDIR}/${repo}" "${CATEGORY}/${PN}/${repo}"
}

# @FUNCTION: craft-app_src_unpack
# @DESCRIPTION:
# Clones the app, its build inputs and its crates.
craft-app_src_unpack() {
	git-r3_src_unpack

	if [[ -f ${S}/craft-i18n.rev ]]; then
		_craft-app_fetch_input craft-i18n "$(<"${S}"/craft-i18n.rev)"
	fi

	# ci.yml, release.yml and freebsd.yml name the same commit
	local refs
	refs=$(grep -rhoE 'craft-fonts-ref: *[0-9a-f]{40}' "${S}"/.github/workflows \
		| awk '{print $2}' | sort -u)
	case $(wc -w <<<"${refs}") in
		0) ;;
		1) _craft-app_fetch_input craft-fonts "${refs}" ;;
		*) die "the workflows name more than one craft-fonts commit: ${refs}" ;;
	esac

	_craft-app_cargo_fetch
}

# @FUNCTION: _craft-app_cargo_fetch
# @INTERNAL
# @DESCRIPTION:
# cargo_live_src_unpack without `cargo vendor`, which refuses one version of
# a package from two git sources: the apps' craft-libs pins bring winprint
# 0.2.1 (Windows only) from two winprint.rs commits, and vendor takes every
# platform's dependencies. Instead the build reads cargo's own cache offline
# from a CARGO_HOME of its own: the shared registry in DISTDIR is fetched into
# here, and only read afterwards. Only the target's dependencies are fetched,
# as for upstream's own Arch packages.
_craft-app_cargo_fetch() {
	_cargo_check_initialized

	local distdir=${PORTAGE_ACTUAL_DISTDIR:-${DISTDIR}}
	local registry=${ECARGO_REGISTRY_DIR:-${distdir}/cargo-registry}
	addwrite "${registry}"
	mkdir -p "${registry}" || die

	pushd "${S}" >/dev/null || die
	einfo "${CARGO} fetch --locked --target $(rust_abi)"
	CARGO_HOME="${registry}" "${CARGO}" fetch --locked --target "$(rust_abi)" \
		|| die "cargo fetch failed"
	popd >/dev/null || die

	# writes the config, exports CARGO_HOME=${ECARGO_HOME} for later phases
	cargo_gen_config
	# drop its source replacement: there is no vendor directory
	sed -i -e '/^\[source\.gentoo\]$/,/^local-registry = /d' \
		"${ECARGO_HOME}"/config.toml || die
	grep -q 'replace-with' "${ECARGO_HOME}"/config.toml \
		&& die "cargo config still replaces crates-io"

	# the .crate files are only read; index and git databases are copied,
	# as cargo may lock or update them
	mkdir -p "${ECARGO_HOME}"/registry "${ECARGO_HOME}"/git || die
	ln -s "${registry}"/registry/cache "${ECARGO_HOME}"/registry/cache || die
	cp -a "${registry}"/registry/index "${ECARGO_HOME}"/registry/ || die
	if [[ -d ${registry}/git/db ]]; then
		cp -a "${registry}"/git/db "${ECARGO_HOME}"/git/ || die
	fi
}

# @FUNCTION: _craft-app_no_startup_check
# @INTERNAL
# @DESCRIPTION:
# Makes the shared set_startup_update_check store false whatever it is asked.
_craft-app_no_startup_check() {
	local sig='fn set_startup_update_check(&mut self, on: bool) {'
	local files
	mapfile -t files < <(grep -rlF --include='*.rs' "${sig}" .)
	[[ ${#files[@]} -eq 1 ]] \
		|| die "expected one set_startup_update_check, found: ${files[*]:-none} (set CRAFT_UPDATE_CHECK)"
	craft-app_replace "${files[0]}" "${sig}" "${sig}
        // Gentoo: Portage updates this copy, so no check at start
        let on = on && false;"
}

# @FUNCTION: craft-app_src_prepare
# @DESCRIPTION:
# Appends +<short sha>-gentoo to the [workspace.package] version and turns off
# the startup update check (CRAFT_UPDATE_CHECK).
craft-app_src_prepare() {
	default

	local sha
	sha=$(git -C "${S}" rev-parse --short HEAD) || die
	local version
	version=$(sed -n '/^\[workspace\.package\]$/,/^\[/s/^version *= *"\(.*\)"$/\1/p' Cargo.toml)
	[[ ${version} =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] \
		|| die "no plain X.Y.Z version in Cargo.toml [workspace.package]: '${version}'"
	CRAFT_VERSION="${version}+${sha}-gentoo"
	sed -i -e "/^\[workspace\.package\]$/,/^\[/s/^version *= *\"${version}\"$/version = \"${CRAFT_VERSION}\"/" \
		Cargo.toml || die
	grep -qF "version = \"${CRAFT_VERSION}\"" Cargo.toml || die "version stamp not applied"

	case ${CRAFT_UPDATE_CHECK} in
		shared) _craft-app_no_startup_check ;;
		custom|none) ;;
		*) die "CRAFT_UPDATE_CHECK: unknown value '${CRAFT_UPDATE_CHECK}'" ;;
	esac
}

# @FUNCTION: craft-app_src_compile
# @DESCRIPTION:
# Builds CRAFT_PACKAGES with CRAFT_FEATURES and the build inputs. When the app
# has a man-and-completions example, it is built in the same cargo run, so
# that the dependencies are built once with one set of features, and then
# writes the CLI's man pages and shell completions.
craft-app_src_compile() {
	if [[ -d ${WORKDIR}/craft-i18n ]]; then
		export CRAFT_I18N_DIR="${WORKDIR}/craft-i18n" CRAFT_I18N_REQUIRED=1
	fi
	if [[ -d ${WORKDIR}/craft-fonts ]]; then
		export CRAFT_FONTS_DIR="${WORKDIR}/craft-fonts" CRAFT_FONTS_REQUIRED=1
	fi

	local p args=()
	for p in "${CRAFT_PACKAGES[@]}"; do
		args+=( -p "${p}" )
	done
	[[ -n ${CRAFT_FEATURES} ]] && args+=( --features "${CRAFT_FEATURES}" )
	args+=( --bins )

	local docs=
	if [[ -n $(find . -path ./target -prune -o \
		-path '*/examples/man-and-completions.rs' -print -quit) ]]; then
		docs=1
		args+=( --example man-and-completions )
	fi

	cargo_src_compile "${args[@]}"

	if [[ -n ${docs} ]]; then
		"$(cargo_target_dir)"/examples/man-and-completions "${T}"/cli-docs \
			|| die "man-and-completions failed"
	fi
}

# @FUNCTION: craft-app_src_install
# @DESCRIPTION:
# Installs what package.sh stages for a stable deb.
craft-app_src_install() {
	local target p
	target=$(cargo_target_dir)
	for p in "${CRAFT_PACKAGES[@]}"; do
		dobin "${target}/${p}"
	done

	local docs=${T}/cli-docs cli=${CRAFT_APP}-cli
	if [[ -d ${docs} ]]; then
		doman "${docs}"/*.1
		newbashcomp "${docs}/${cli}.bash" "${cli}"
		dozshcomp "${docs}/_${cli}"
		dofishcomp "${docs}/${cli}.fish"
	fi

	local pkg=packaging/linux id=${CRAFT_APP_ID}
	domenu ${pkg}/${id}.desktop

	if [[ -f ${pkg}/${id}.mime.xml ]]; then
		insinto /usr/share/mime/packages
		newins ${pkg}/${id}.mime.xml ${id}.xml
	fi

	if [[ -f ${pkg}/${id}.thumbnailer ]]; then
		insinto /usr/share/thumbnailers
		doins ${pkg}/${id}.thumbnailer
	fi

	sed -e "s/@VERSION@/${CRAFT_VERSION}/g" \
		-e "s/@DATE@/$(git -C "${S}" log -1 --format=%cs || die)/g" \
		${pkg}/${id}.metainfo.xml.in > "${T}"/${id}.metainfo.xml || die
	insinto /usr/share/metainfo
	doins "${T}"/${id}.metainfo.xml

	insinto /usr/share/icons
	doins -r assets/app-icon/hicolor

	einstalldocs
	# the third-party notices package.sh ships
	for p in NOTICE ATTRIBUTION.md; do
		if [[ -f ${p} ]]; then
			dodoc ${p}
		fi
	done
}

fi

EXPORT_FUNCTIONS src_unpack src_prepare src_compile src_install
