# ⚙️ GitHub workflows

| Workflow | Runs on | Does |
| --- | --- | --- |
| [**Checks**](checks.yml) | push to `main`, PRs, manual | Format, lint and evaluate the hosts — the primary gate |
| [**Cache**](cache.yml) | push to `main` touching build inputs, manual | Build allowlisted derivations and push them to Cachix |
| [**Secret scan**](gitleaks.yml) | push to `main`, PRs, manual | gitleaks over the working tree |
| [**Build NixOS host**](build-host.yml) | manual | Build one host or all, upload the closure as a NAR |
| [**Mirror to GitLab**](gitlab-mirror.yml) | every push and branch delete, manual | Mirror all branches and tags to the GitLab instance |

## Checks

Runs the flake's own `checks` outputs, so CI and a local `nix flake check` agree.

- **`format-and-lint`** builds `checks.x86_64-linux.{treefmt,pre-commit}`:
  treefmt (deadnix, statix, alejandra, shfmt) must leave the tree unchanged,
  and the gitleaks, detect-private-keys and `statix check` pre-commit hooks
  must pass. Fast.
- **`eval-hosts`** is a matrix that evaluates each host's toplevel to a
  derivation without building it. `wsl` and `lenovo-legion-go` are left out
  (see `parts/checks.nix`): they fail to evaluate for pre-existing reasons, and
  that is why the job targets the check attributes rather than running
  `nix flake check`, which would evaluate every `nixosConfiguration`.

Checks never cache; that is `cache.yml`'s job.

## Cache

Skips pushes that change only Markdown, `docs/` or other workflows, and is the
only job that saves the flake-input cache.
[`.github/scripts/cache.sh`](../scripts/cache.sh) dry-runs each evaluable
host's toplevel, keeps the derivations that would be built and whose names
match [`.github/cache-allowlist`](../cache-allowlist), builds them, and pushes
their closures to the public `viicslen-nix` Cachix cache (5 GB free tier).
Cachix skips paths already on cache.nixos.org.

> [!TIP]
> To cache another package, add its name to the allowlist. Free software only:
> the cache is public. Needs the `CACHIX_AUTH_TOKEN` repository secret.

## Mirror to GitLab

Clones the repo bare and force-pushes every branch and tag, pruning deleted
ones. Dependabot runs get no secrets and are skipped; the next push mirrors
their branches. Needs the `GITLAB_TOKEN` repository secret.

## Shared setup

[`.github/actions/setup-nix-build`](../actions/setup-nix-build) is the
composite action behind the build jobs: it installs Nix with flakes, configures
the nix-community Cachix cache, and restores `~/.cache/nix` (the fetched flake
inputs) keyed on every `flake.lock`. Pass `free-disk-space: 'true'` to delete
the runner's preinstalled toolchains first; only `build-host.yml` does.
