# AGENTS.md

Instructions for AI coding agents (Claude Code, Opencode, Antigravity, and any
other assistant) working in this repository. There is deliberately no
`CLAUDE.md`: Claude Code reads this file directly. For general architecture,
the host list, and feature overview, see
[README.md](./README.md).

## Resource safety — CRITICAL

This repo *is* a live NixOS host (`/etc/nixos`). A runaway `nix` evaluation or
build can exhaust RAM and lock the user out of their own machine — this has
already happened. Treat every heavy Nix invocation as dangerous.

- **One at a time.** Never run more than one `nix` process concurrently. Never
  background a Nix eval/build (`&`, `run_in_background`) or stack them — they
  pile up and OOM the box.
- **Cap the memory.** Wrap any whole-system evaluation, build, or dry-build in a
  memory-limited scope so the kernel kills the command instead of freezing the
  session:

  ```bash
  systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=0 \
    nix eval .#nixosConfigurations.<host>.config.<option>
  ```

  If user-cgroup delegation is unavailable, fall back to
  `GC_MAXIMUM_HEAP_SIZE=8G nix …`.
- **Builds** additionally pass `--cores 3 --max-jobs 2`
  (e.g. `nixos-rebuild … --cores 3 --max-jobs 2`).
- **Check RAM first.** Run `free -g`; if free memory is tight, stop and tell the
  user — do not launch the eval.
- **Prefer narrow evals.** Validate a change by evaluating the *specific option
  you touched* (e.g. `…config.programs.ssh.settings`), never
  `…system.build.toplevel` by default.
- **A full capped dry-build** (`nixos-rebuild dry-build` or a `toplevel` eval)
  **is allowed only after asking the user first** — and still capped, single,
  and foreground.
- **Never run `switch`/`boot`/`test` yourself.** The user runs real rebuilds.
  You edit files and, at most, do the capped checks above.

## Working style

- Be concise. Confirm completions in a line; reserve detail for errors or when
  asked.
- **Pull before the first edit.** Run `just pull` once per task, before
  changing any file: it pulls the root, then checks out and pulls `main` in
  every submodule. If it stops on a dirty tree or a conflict, report it to the
  user and leave their changes as they are.
- Fix root causes, not symptoms — grep every caller before patching one path.
- If a change is shown not to work, roll it back before layering another fix.
  Don't stack speculative fixes.
- **Root needs the user's click.** On graphical hosts a tty-less `sudo` pops a
  password dialog (askpass, `desktop` preset). Call `sudo`, never `sudo -n`,
  and say beforehand what you are about to run as root. The rebuild ban above
  still applies.
- **Read the context before you touch a directory.** The gotchas, workflows and
  story behind a directory's files — what was tried, why the obvious shape is
  wrong, what it cost — live in `docs/context/`, which mirrors the repo:
  directory `<dir>` maps to `docs/context/<dir>.md`, or to
  `docs/context/<dir>/README.md` when a subdirectory has context of its own; the
  repo root's is `docs/context/README.md`. Nothing loads it for you and no
  comment points at it: check for the file matching the directory you are
  editing and each parent up to the repo root, as part of reading the code,
  every time.
- **A subflake has context in two places.** `flakes/<x>` keeps its own
  `docs/context/` (and sometimes an `AGENTS.md`) the same way, and what matters
  from this repo's side is here in `docs/context/flakes/README.md` and, for the
  subflakes that have one, `docs/context/flakes/<x>.md`. Read both sides.
- **Context goes in `docs/context/`, not in the code.** Write the *why* in the
  file mirroring the directory it concerns — the repo root included —
  creating it when a directory earns one. A `<dir>.md` becomes
  `<dir>/README.md` once a subdirectory gets its own file. This file holds only
  what almost every task needs; everything about one area is in
  `docs/context/`. Keep each fact in exactly one of the two.
- **Modules stay decoupled.** A module under `modules/` learns about the rest
  of the system from upstream NixOS / home-manager options
  (`virtualisation.oci-containers.backend`,
  `hardware.nvidia-container-toolkit.enable`), never from another repo
  module's `modules.*` options. The one exception is the `containers`
  submodules, which share `modules.containers.settings`. Presets and hosts
  set `modules.*` freely; that is configuration, not coupling.
- **Never put a dotfile or dotdir directly in `$HOME`.** Config belongs in
  `$XDG_CONFIG_HOME`, mutable data in `$XDG_DATA_HOME`, logs/history in
  `$XDG_STATE_HOME`, throwaway output in `$XDG_CACHE_HOME` — read each with its
  spec default (`''${XDG_CONFIG_HOME:-$HOME/.config}`), never hardcoded. This
  covers home-manager `home.file.".foo"`, an `age.secrets.<n>.path`, and any
  wrapper script that invents a private directory. A tool that only offers a
  `$HOME`-relative knob gets wrapped with the XDG path, not accommodated.
- **Comments in `.nix` files are one line, at the trap they guard.** A line
  that must not be "simplified" — a `follows` that must stay absent, a label
  order baked into a systemd unit, a literal nix cannot compute — carries a
  one-line warning where an editor will hit it. The reasoning behind it lives
  in `docs/context/`; the comment says what not to do, not where to read more.

## Vocabulary

- **host** — a machine config under `hosts/<name>/`, listed with its presets in
  `hosts/default.nix`. `parts/hosts.nix` adds a `hosts/<name>/home.nix` to
  home-manager automatically; don't import it from the host's `default.nix`.
- **preset** — a module bundle hosts opt in to: `presets/<name>` (`base`,
  `desktop`, `dev`, `personal`, `linode`, `ai`), plus `work` and `homelab`,
  private repos taken as inputs. Anything that maps the homelab goes in
  `homelab`, never in this public repo.
- **`modules.presets.desktop.enable`** — true on graphical hosts; `dev`, `work`
  and `personal` gate their GUI packages behind it.
- **module** — a `default.nix` anywhere under `modules/{nixos,home-manager}`,
  discovered automatically and imported by presets and hosts as
  `nixosModules.<category>.<name>` / `homeModules.<category>.<name>`. A path
  component starting with `_` is skipped.
- **parts/** — the root flake's flake-parts modules, auto-imported. `flake.nix`
  only declares inputs.
- **subflake** — a git submodule flake under `flakes/*` (`lib`, `packages`,
  `home`, `ai`, `zed`, `nixvim`, `niri`, `hyprland`, `dms`), each a separate
  upstream repo (`viicslen-nix/*`). `home` holds the shell modules shared with
  the phone, `ai` the AI-harness config.
- **vlib / viicslen-lib** — the helper library in `flakes/lib`: `inputs.self.lib`
  in modules, `inputs.viicslen-lib.lib` in `parts/`.
- **omniflake** — an index of pinned flakes. 19 dependencies, home-manager
  included, come from it instead of being inputs, so `flake.lock` doesn't list
  them.
- **overlays** — `overlays/default.nix` exposes `pkgs.unstable`, `pkgs.stable`,
  `pkgs.local` (the `packages` subflake) and `pkgs.inputs.<flake>`.
- **disko layout** — a disk layout function in `disko/<name>.nix`, called by hosts
  as `diskoLayouts.<name> {device = "…";}`.
- **`modules.desktop.shell`** — which shell autostarts in a graphical session
  (`dms`, `caelestia`, `exo`, `noctalia`, `none`).
- **`modules.desktop.monitors`** — output layout keyed by connector name, for both
  niri and Hyprland. Rotation is applied before positioning, so a portrait
  output is 1080 wide.
- **`modules.containers.settings`** — the one place the container engine
  (`backend`, `"docker"` / `"podman"`) and its shared knobs are set.
- **`modules.programs.opencode`** — opencode 2.x; v1 is
  `modules.programs.opencode1`.
- **just** — the task runner; `Justfile` holds the canonical recipes. Don't
  hand-roll `nixos-rebuild` / `nix flake update` when a recipe already exists.
  **nh** (`nh os …`) is the rebuild helper behind `just upgrade`.

## Gotchas

- **`git add` new files before evaluating.** The flake source is `git+file://`,
  so an untracked file is invisible to nix, in the root and inside a submodule.
  The error (`does not provide attribute …`, or a skill or module that silently
  doesn't exist) never names the real cause.
- **Hosts build the root `flake.lock`'s pins, never a subflake's.** A change to a
  subflake's *files* needs only a commit inside the submodule. A change to its
  *inputs* or `flake.lock` does nothing until that lock is committed and the root
  runs `nix flake update <x>`.
- **Run `just lint` before committing.** It runs the same treefmt and pre-commit
  checks CI runs, through a memory-capped nix build, so it counts as your one nix
  process. `just fmt` fixes most findings; repeated keys are fixed by hand (three
  or more `services.x = …; services.y = …;` siblings must be one
  `services = { … };`).
- **Never edit generated text.** `flake.nix`'s `nixConfig` block comes from
  `caches.nix` (`just sync-caches`), `docs/inventory/` from `just inventory --all
  --save` (regenerate it when a change moves what a host installs), and a
  vendored `SKILL.md` from upstream (`just update-skills`).
- **"What does host X install / who enables Y?" → `just inventory`.** It lists
  packages, `modules.*`, programs, services, containers and repo-defined units
  for the current host (`<host>` or `--all` for others), each with the file that
  defined it. Use `--json` and filter it rather than grepping presets by hand;
  `--dupes` lists packages defined in more than one place. Each host is one
  capped, foreground eval of about 10 s, so it is within the resource rules
  above.
- **`mkIf false` is still a definition.** It fails when the option's module isn't
  imported (`The option … does not exist`). Gate on existence with
  `optionalAttrs (options.programs ? niri) {…}`.
- **`home-manager.useGlobalPkgs = true`**, so any hm-level `nixpkgs.overlays` /
  `nixpkgs.config` is **ignored at runtime** and only emits a deprecation
  warning. Apply overlays at the system level, not in hm modules.
- **`lib` is extended repo-wide.** Every module has `mkEnabledOption` in its
  ordinary `lib`; use it instead of `mkEnableOption … // {default = true;}`.
- **Renamed attrs.** Prefer current names: `pkgs.<x>` over `pkgs.xorg.<x>`,
  `stdenv.hostPlatform.system` over `pkgs.system`. nixpkgs prints eval warnings
  for the old ones.
- **Never force-push `main` or push unsigned commits**, here or in a subflake.
  The user's role bypasses the ruleset that forbids it, so nothing will stop you.

## Before you…

Paths are under `docs/context/`.

- **update inputs or a lock, or run an `update-*` recipe** → `flakes/README.md`
- **add, remove or `follows` a flake input** → `README.md` (omniflake, dropped
  `follows`, voided caches)
- **add a binary cache, or chase an unexpected source build** → `README.md`
- **chase a fetch failure**: `cannot download … from any mirror` → `README.md`; a
  private GitHub repo or release asset → `presets/base.md`
- **compare whether a refactor changed behaviour** → `README.md` (the toplevel
  hash always changes)
- **add or bump a local package** → `flakes/packages.md`
- **add, vendor, patch or retire an AI skill** → `flakes/ai.md`, then
  `flakes/ai/AGENTS.md` in the submodule
- **add an MCP backend, or debug a dead one** → `flakes/ai.md`
- **change Claude Code settings, hooks or plugins** → `flakes/ai.md`
- **move a package between presets, or to `home.packages`** → `presets/README.md`
- **write a module** → `modules/README.md`; a container →
  `modules/nixos/containers/README.md`
- **add a GitHub action, or cache a package in CI** → `.github/workflows.md`

## Keep docs current

These docs drift. When your change makes them wrong, fix them in the same task
(no separate ask needed):

- **README.md** — update when you add/remove a host, desktop environment, dev
  shell, or `just` recipe, or otherwise change user-facing architecture.
- **`docs/context/`** — the file mirroring the directory you changed, when the
  change makes its story wrong or you discover a new gotcha there. No file there
  yet and the change has a story? Start one. If the gotcha is met through a task
  rather than a directory, add a line to "Before you…".
- **AGENTS.md (this file)** — loads into every session, so add a gotcha here only
  if it applies to almost every task. Also update it when you add or rename a
  preset/subflake, or change a workflow every agent follows. Verify a claim (that
  a file, flag, or recipe exists) before adding it.
