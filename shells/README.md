# 🐚 Development shells

`nix develop` environments, exported as `devShells.<system>.<name>` by
[`parts/shells.nix`](../parts/shells.nix). Each one installs the repo's
pre-commit hooks on entry, then `exec`s zsh.

| Shell | Command | Brings |
| --- | --- | --- |
| **laravel** | `nix develop .#laravel` | PHP with xdebug, imagick and redis, Composer, Node 22 + corepack, Bun, Stripe CLI, DDEV, Cypress (system binary) |
| **kubernetes** | `nix develop .#kubernetes` | kubectl, Helm + helm-secrets (vals backend), k9s, popeye, stern, minikube |
| **python** | `nix develop .#python` | Python 3 |

> [!NOTE]
> There is no default `devShell`. The repo's own rebuild tools (`just`, `nh`,
> `nom`, `dix`) come from [`shell.nix`](../shell.nix), which `.envrc` loads
> through direnv.

## Using one elsewhere

From another project's `.envrc`:

```bash
use flake /etc/nixos#laravel
```

## Adding a shell

1. Write `shells/<name>.nix` as `{pkgs, ...}: pkgs.mkShell { … }`.
2. Add it to [`default.nix`](default.nix), passing the `pkgs` it receives —
   re-importing nixpkgs there loses `allowUnfree`.
3. `git add` it, then `nix develop .#<name>`.
