# CONTEXT

Adding and bumping the local packages in `flakes/packages`. The recipes and the
basic rules for a package file are in the subflake's own
[README.md](../../../flakes/packages/README.md) ("Bumping" and "Adding or bumping
a package"); this file adds what goes wrong.

The recipes live in the subflake (`flakes/packages/Justfile`, implemented by
`flakes/packages/scripts/packages.sh`); the root `Justfile` only aliases them.
Commit in the submodule, and `git add` any new file first, or the flake cannot
see it.

## Expect source builds

`flakes/packages` (superset, php, custom scripts, …) builds from source on every
input bump, so expect slow rebuilds there. The only ones cached are those named
in `.github/cache-allowlist`
([.github/workflows.md](../.github/workflows.md)). The lantian/CachyOS cache can
also be flaky or down.

## Interpolate the version into the tag

Write `tag = "v${version}"` (or `"v${finalAttrs.version}"`), never a literal
`rev = "v3.2.1"`. With a literal rev, nix-update rewrites `version` only, so the
package silently keeps building the old source at the old hash.

A rev-pinned package needs a `<base>-unstable-<date>` version: that suffix is
what makes `outdated` and `bump` follow the default branch's newest commit,
keeping `<base>`.

## `outdated` and `bump`

`just packages` lists the attrs. An attr is the path under `by-name/`
(`t3code.nightly`, `superset.cli`, bare `coderabbit`).

`just outdated` compares every one against upstream's latest version: GitHub
releases, else npm / PyPI / the vendor's own endpoint (`latest_other` in the
script; extend it there for a new upstream kind). Read-only, uses `gh` + `curl`;
`-` = the repo has no matching release.

`just bump <attr>` wraps `nix-update --flake`. Version autodetect only works for
github/gitlab/pypi/npm/crates upstreams; otherwise pass `--version <x>`, or
`--version skip` to refresh the hash of a re-uploaded binary. A package directory
may carry a `nix-update-args` file (one argument per line) that `bump` passes
first: `t3code.nightly` uses it to track nightly tags, and the script moves it to
a stable release published after the last nightly. Multi-platform `fetchurl` needs
a second pass with `--system aarch64-linux`.

`just bump-all` sweeps every package carrying a src hash and lists the ones it
couldn't resolve; `just bump-outdated` bumps exactly what `just outdated` flags.
A package with a `manual-bump` file is never flagged: `orca-slicer.nightly` is a
long compile, so `just update` must not move it.

Upstreams with no forge:

- **`vivaldi-stable` / `vivaldi-snapshot`**: `bump` reads the newest build of
  that channel out of Vivaldi's apt index
  (`./scripts/packages.sh vivaldi-latest <channel>`). Their shared body lives in
  `flakes/packages/builders/vivaldi.nix`; `version` and `src` stay in the
  per-channel file because nix-update rewrites the file where `src` is defined.
- **`betterbird`**: `outdated` follows its `get.php` redirect, and `bump` targets
  `betterbird.unwrapped`, because on the `wrapThunderbird` output nix-update
  moves `version` but never the hash. Upstream deletes superseded tarballs, so a
  stale pin fails with a 404 rather than just falling behind.

## npm-registry packages carry a generated `package-lock.json`

A registry tarball usually ships none, so `openwiki` and `laravel.cloud-cli` keep
one in their `by-name/` dir. A shipped `npm-shrinkwrap.json` outranks it for both
npm and `fetchNpmDeps`, so `postPatch` deletes it: openwiki 0.11 started shipping
one, and the symptom is an `npm-deps` hash mismatch on a fresh hash.

The lock is produced by running
`npm install --package-lock-only --ignore-scripts --legacy-peer-deps` against the
published `package.json` with `devDependencies` and `scripts` stripped. npm
errors with `Cannot read properties of null (reading 'edgesOut')` if they stay,
or on a pnpm `catalog:` spec. The peer flag is there because, since 0.7,
openwiki's `deepagents` pins `langsmith <0.10` against openwiki's own `^0.10.5`;
`npmFlags` repeats it.

For any package whose dir holds a `package-lock.json`, `just bump` (and so
`bump-outdated` / `just update`) runs nix-update `--src-only`, then `npm_lock` in
`packages.sh` regenerates the lock and `npmDepsHash`; a stale lock makes npm
re-resolve offline and die on `ENOTCACHED`. Both it and `postPatch` strip
`package.json` with `builders/strip-package-json.js`. openwiki's better-sqlite3
compiles from source, so budget for that too.
