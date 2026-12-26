# Oubliette Gentoo Overlay

[![gentoo qa-reports](https://img.shields.io/badge/gentoo-QA%20check-6E56AF.svg)](https://qa-reports.gentoo.org/output/repos/oubliette.html)
[![pkgcheck](https://github.com/nabbi/oubliette-overlay/actions/workflows/pkgcheck.yml/badge.svg)](https://github.com/nabbi/oubliette-overlay/actions/workflows/pkgcheck.yml)

**Oubliette** is a personal, unofficial Portage overlay of forgotten or patched ebuilds. Packages that need more explanation carry a `README.md` in their directory.

Why the packages are here (`scripts/package-metrics -v` lists them):

<!-- package-metrics -->
| | packages |
|---|--:|
| not in ::gentoo | 110 |
| newer than ::gentoo | 11 |
| fixes on top of ::gentoo | 15 |
| acct-group / acct-user | 24 |
| **total** (206 ebuilds) | **160** |
<!-- /package-metrics -->

Related repositories:

* [oubliette-patches](https://github.com/nabbi/oubliette-patches) — supplemental patches used by some ebuilds.
* [oubliette-distfiles](https://github.com/nabbi/oubliette-distfiles) — files ebuilds download from a pinned commit: patches a USE flag asks for, and dependency tarballs (npm, Go vendor, Rust crates). `scripts/go-dist-vendor <category>/<package> <owner/repo> <tag>` writes a Go package's vendor tarball there; Go packages with a golang-dist fork get theirs from the fork instead (`scripts/golang-dist-deps`).
* [oubliette-overlay-dev](https://github.com/nabbi/oubliette-overlay-dev) — experimental development sandbox.

## Install

```shell
eselect repository enable oubliette
emaint sync -r oubliette
```
