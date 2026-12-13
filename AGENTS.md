# oubliette overlay: notes for agents

A Gentoo overlay (`masters = gentoo`). Ebuilds live at `<category>/<package>/`.

## Manifests are thick

Every `Manifest` carries `EBUILD`, `AUX` and `MISC` digests, not just `DIST`.
Any change to an ebuild, `metadata.xml` or a file under `files/` needs the
package's Manifest regenerated in the same commit:

    (cd <category>/<package> && pkgdev manifest)

CI runs `.github/scripts/verify-manifest.sh`, which fails on any stale digest
(pkgcheck only checks `DIST`). Run it from the repo root before pushing.

## Git hooks

`scripts/git-hooks/pre-commit` regenerates the Manifest of every package with
staged changes and refreshes README.md's package metrics. Git does not enable
it from the repo, so once per clone:

    git config core.hooksPath scripts/git-hooks

Claude Code sessions set this on start (`.claude/settings.json`). Never commit
with `--no-verify` to get past it; fix what it reports.

## Commits

- Subject: `<category>/<package>: <change>`, lowercase, short; `scripts:` for
  tooling. The body says why.
- One package or topic per commit.
- Commit or push only when asked.

## CI failures

See `.claude/skills/ci-triage/SKILL.md`.
