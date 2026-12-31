# CONTEXT

What holds across presets. Each preset's own story is in the file beside this
one.

## What goes where

Each preset is `default.nix` (system) plus `home.nix` (home-manager, wired with
`home-manager.sharedModules = [./home.nix]`). User apps go in `home.packages`;
`environment.systemPackages` is only for what root or the system needs. Hosts
carry machine facts and host-only apps.

- `base` is universal and server-safe.
- `desktop` carries **all** graphical/physical-machine config (fonts, printing,
  avahi, libinput, compositor imports, wayland overlay + caches, sound,
  bluetooth, grub-on-EFI loader defaults, GUI env). Every graphical host,
  including the KDE handheld, must list it.
- `dev` is general coding tools, `work` only employer access, `personal` your own
  apps.
- `ai` is the AI harnesses and the CLIProxyAPI proxy. `dev` imports it; a home
  host lists it directly.
- `work` and `homelab` are the private `viicslen-nix/work` and
  `viicslen-nix/homelab` repos, same-named `flake = false` inputs.

`parts/presets.nix` wires them.

## Adding or moving a package

A package a module already installs is never listed raw too (`just inventory
--dupes`). Moving a package into `home.packages` needs a collision check:
`home.path` is a plain `buildEnv`, unlike the system profile, which silently
ignores collisions ([dev.md](dev.md)).

## Gating GUI packages

`modules.presets.desktop.enable` is declared in `base` (default false) and set
true by `desktop`. `dev`/`work`/`personal` gate their GUI-only packages behind it
(`lib.optionals desktop [ … ]`) so headless hosts (WSL) don't pull GUI apps. In
home-manager, read it via `osConfig.modules.presets.desktop.enable`.

## MCP servers

A preset that adds one to `modules.programs.ai.mcps` follows the MCP sections of
[flakes/ai.md](../flakes/ai.md): how the credential arrives, and which servers
belong in Bifrost instead.
