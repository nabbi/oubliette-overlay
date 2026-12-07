#!/usr/bin/env bash
# Verify the EBUILD, AUX and MISC entries of every Manifest against the tree.
# pkgcheck only looks at DIST entries, so an ebuild edited without
# `pkgdev manifest` passes it and then fails digest verification on sync.
#
# Fails on: size or hash mismatch, an entry whose file is gone, and a file
# that has no entry. Run from the repository root; exits 1 on any finding.

set -u
shopt -s nullglob globstar

fail=0

err() {
	# $1 = file to annotate, $2 = message
	if [[ -n ${GITHUB_ACTIONS:-} ]]; then
		echo "::error file=$1,title=stale Manifest::$2"
	else
		echo "$2" >&2
	fi
	fail=1
}

hash_of() {
	case $1 in
		BLAKE2B) b2sum "$2" ;;
		SHA512) sha512sum "$2" ;;
		*) return 1 ;;
	esac | cut -d' ' -f1
}

for ebuild_dir in */*/; do
	pkg=${ebuild_dir%/}
	ebuilds=("$pkg"/*.ebuild)
	(( ${#ebuilds[@]} )) || continue

	manifest=$pkg/Manifest
	if [[ ! -e $manifest ]]; then
		err "$pkg" "$pkg: no Manifest"
		continue
	fi

	declare -A listed=()

	while read -r type name size hashes; do
		case $type in
			EBUILD | MISC) path=$pkg/$name ;;
			AUX) path=$pkg/files/$name ;;
			*) continue ;;
		esac
		listed[$path]=1

		if [[ ! -f $path ]]; then
			err "$manifest" "$manifest: $type $name is listed but the file is missing"
			continue
		fi

		got=$(stat -c %s "$path")
		if [[ $got != "$size" ]]; then
			err "$manifest" "$path: size $got, Manifest says $size"
			continue
		fi

		# shellcheck disable=SC2086
		set -- $hashes
		while (( $# >= 2 )); do
			if got=$(hash_of "$1" "$path") && [[ $got != "$2" ]]; then
				err "$manifest" "$path: $1 does not match the Manifest"
				break
			fi
			shift 2
		done
	done < "$manifest"

	for path in "${ebuilds[@]}" "$pkg"/metadata.xml "$pkg"/files/**; do
		[[ -f $path ]] || continue
		[[ -n ${listed[$path]:-} ]] || err "$manifest" "$path: no entry in the Manifest"
	done

	unset listed
done

if (( fail )); then
	echo "Run 'pkgdev manifest' in each package above and commit the Manifest" >&2
fi
exit $fail
