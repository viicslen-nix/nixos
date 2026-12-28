<div align="center">

# ❄️ viicslen's NixOS

**One flake, six machines, everything declarative.**

[![NixOS unstable](https://img.shields.io/badge/NixOS-unstable-5277C3?style=flat-square&logo=nixos&logoColor=white)](https://nixos.org)
[![flake-parts](https://img.shields.io/badge/built_with-flake--parts-7EBAE4?style=flat-square&logo=nixos&logoColor=white)](https://flake.parts)
[![Home Manager](https://img.shields.io/badge/Home_Manager-integrated-41439A?style=flat-square)](https://github.com/nix-community/home-manager)
[![niri](https://img.shields.io/badge/WM-niri-E0A458?style=flat-square)](https://github.com/YaLTeR/niri)
[![Stylix](https://img.shields.io/badge/theme-material--darker-212121?style=flat-square)](https://github.com/nix-community/stylix)
[![Checks](https://img.shields.io/github/actions/workflow/status/viicslen-nix/nixos/checks.yml?style=flat-square&label=checks)](https://github.com/viicslen-nix/nixos/actions/workflows/checks.yml)

</div>

> [!NOTE]
> A personal configuration, shaped around my hardware and habits. Borrow from
> it, but don't apply it as-is.

Hosts pick **presets** (bundles of config), presets import **modules**, and
the bigger pieces live in **subflakes**, each its own repo. Every file under
`parts/` and `modules/` is discovered automatically.

## Hosts

| Host | Machine | Session | Presets |
| --- | --- | --- | --- |
| `dostov-dev` | Intel + NVIDIA workstation | niri, Hyprland | all but `linode` |
| `home-desktop` | Intel + NVIDIA desktop, CachyOS kernel | niri, Hyprland | all but `linode` |
| `asus-zephyrus-gu603` | ASUS Zephyrus G16, NVIDIA PRIME | niri | all but `linode` |
| `lenovo-legion-go` | Legion Go handheld on [Jovian](https://github.com/Jovian-Experiments/Jovian-NixOS) | Steam, Plasma 6 | base · desktop |
| `wsl` | [NixOS-WSL](https://github.com/nix-community/NixOS-WSL) | headless | base · dev · work · personal · homelab |
| `agents` | Proxmox LXC for AI agents | headless | base · dev · work · personal · homelab |

All `x86_64-linux`, declared in [`hosts/default.nix`](hosts/default.nix). What
each one installs, and from which file, is generated into
[`docs/inventory`](docs/inventory).

## Presets

| Preset | Brings |
| --- | --- |
| **base** | Every host: Home Manager, agenix, zsh, CLI tools, binary caches |
| **desktop** | Everything graphical: compositors, shell, Stylix, fonts, sound, printing |
| **dev** | Coding tools, containers, toolchains, editors; imports `ai` |
| **ai** | AI harnesses and the CLIProxyAPI proxy (home-only) |
| **work** | Employer access: servers, cloud CLIs, company skills, mkcert CA |
| **personal** | My own apps: chat, media, notes, Neovim |
| **homelab** | Private: homelab skills and inventory |
| **linode** | Server template, unused for now |

Each is a `default.nix` (system) plus a `home.nix` (Home Manager). GUI packages
are gated on `desktop`, so headless hosts stay lean.

## Subflakes

| | |
| --- | --- |
| [`ai`](flakes/ai) | One set of skills, agents and MCP servers for every AI harness |
| [`home`](flakes/home) | Shell modules shared with the phone: zsh, tmux, git, starship, … |
| [`niri`](flakes/niri) · [`hyprland`](flakes/hyprland) · [`dms`](flakes/dms) | Compositors and DankMaterialShell |
| [`nixvim`](flakes/nixvim) · [`zed`](flakes/zed) | Editors |
| [`packages`](flakes/packages) | Local packages, with bump tooling |
| [`lib`](flakes/lib) | Helpers: discovery, options, omniflake, skills, containers |

## Desktop

niri with DankMaterialShell, Hyprland as a second session, themed by Stylix
(base16 `material-darker`). Ghostty, Vivaldi, Zen, zsh + starship. Gaming
lives in `nixosModules.functionality.gaming`.

## Usage

```bash
just upgrade              # rebuild and switch via nh (boot / test work too)
just update               # every input, skill and local package
just build home-desktop   # build a host without switching
just inventory            # what this host installs, and which file put it there
just --list               # everything else
```

> [!TIP]
> Big rebuilds are memory-hungry: `just upgrade boot --cores 3 --max-jobs 2`.

`shell.nix` (via direnv) carries the rebuild tools. Project dev shells are in
[`shells/`](shells).

<details>
<summary><b>All recipes</b></summary>

| Area | Recipes |
| --- | --- |
| Deploy | `upgrade` · `full-upgrade` · `rebuild` · `rebuild-path` · `build HOST` · `build-all` · `deploy HOST` · `deploy-all` · `commit-and-upgrade MSG` |
| Update | `update` · `update-main` · `update-input X` · `update-subflake X` · `update-ai` · `omniflake-search TERM` · `sync-caches` |
| Packages | `packages` · `outdated` · `bump ATTR` · `bump-outdated` · `bump-all` |
| Skills | `skills` · `vendor-skills REPO` · `update-skills` · `skill-changes` |
| Dev | `fmt` · `lint` · `check-file F` · `repl` · `inventory [HOST\|--all]` |
| Servers | `tmux-push HOST` · `register-runner` |
| Maintenance | `gc` · `optimize` · `clean` · `history` · `secret NAME` |
| Git | `commit MSG` · `push MSG` · `pull` |

</details>

<details>
<summary><b>Fresh install</b></summary>

From the NixOS live installer, in a clone with submodules:

```bash
./install.sh <host> [path/to/agenix-key]
```

It partitions with the host's disko layout, copies the repo to
`/mnt/etc/nixos`, installs the agenix key and runs `nixos-install`, confirming
each step.

</details>

## Secrets

[agenix](https://github.com/ryantm/agenix), with every secret encrypted to
one portable key (`~/.ssh/agenix-pq`), so a new machine only needs that key
copied in. `just secret <name>` edits one; add its rule to
`secrets/default.nix` first.

## Extending

| To add | Do |
| --- | --- |
| A host | `hosts/<name>/default.nix`, then list it in `hosts/default.nix` |
| A module | A `default.nix` under `modules/{nixos,home-manager}/<category>/<name>/` |
| A flake-parts concern | A file in `parts/` |
| A binary cache | An entry in `caches.nix`, then `just sync-caches` |

[`AGENTS.md`](AGENTS.md) holds the rules for changing this repo, and
[`docs/context/`](docs/context/README.md) explains why things are built the way they are.
