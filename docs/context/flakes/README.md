# CONTEXT

What spans every subflake: which pins hosts build, how they are updated, and
the rules a new or edited subflake has to follow. Each subflake is its own
repo with its own docs; facts about one that only matter from this repo are in
[ai.md](ai.md), [lib.md](lib.md) and [packages.md](packages.md) here.

## Hosts build the root lock's pins, never the subflake's

`flake.nix` sets `self.submodules = true`, so a *local* `path:.` build reads
each subflake's dirty working tree. No `path:./flakes/<x>` input carries a
narHash in `flake.lock`, so a change to a subflake's *files* needs only a commit
inside the submodule.

Its *inputs* do not work that way. The root `flake.lock` holds its own copy of
every transitive node a subflake doesn't `follows` away, and reads the
subflake's `flake.lock` only when it (re-)locks that input: `nix flake update
<name>` copies the subflake's pins over. So a bump committed to
`flakes/<x>/flake.lock` changes nothing a host builds until the root runs `nix
flake update <x>`, and the same re-lock is what adds or drops nodes when a
subflake's input set changes (dropping the hyprland subflake's inputs removed 63
root nodes).

The drift is silent: the root's dms node sat at `8594a41` while `flakes/dms` had
moved to `c8ec045`. Compare

```bash
jq -r --arg i <input> '.nodes[.nodes["<root-input>"].inputs[$i]].locked.rev' flake.lock
jq -r --arg i <input> '.nodes[.nodes[.root].inputs[$i]].locked.rev' flakes/<dir>/flake.lock
```

`<root-input>` is the directory name except for `flakes/lib`, which the root
calls `viicslen-lib`. A `follows` input has no node of its own and cannot drift.

**Commit a subflake's lock before the root re-locks it.** The copy has been seen
to take the submodule's committed `flake.lock` and ignore an uncommitted update,
which leaves the root on the old pins (the incident is in the root
[README.md](../README.md), under the `Justfile`). The update recipes commit it
for you (`lock-subflake`). After a hand-run
`nix flake update --flake path:flakes/<x>`, commit inside the submodule first,
then run the root step and check the pins with the jq pair above.

The flake source is `git+file://`, so a **new** file in a subflake is invisible
until `git add`ed: `nix build` fails with
`does not provide attribute 'packages.<system>.<name>'` rather than anything
pointing at the real cause.

## Update recipes

- `just update` updates every subflake's lock, re-pulls vendored skills, runs
  `bump-outdated` over all local packages, then re-locks all root inputs: last,
  so the root copies every subflake pin. It takes no arguments, because an input
  name there would skip that copy; use `update-input`.
- `just update-main` = root inputs only.
- `just update-input <x>` / `just update-subflake <x>` for one.
  `update-subflake`'s second step, the root `nix flake update <x>`, is the one
  hosts see. For `lib` that step matches nothing, because its root input is
  `viicslen-lib`: follow it with `just update-input viicslen-lib`.
- `just update-ai` is the AI stack in one go: the `ai` subflake's lock, its
  vendored skills, a `bump-outdated` of the `AI_PACKAGES` list in the root
  `Justfile` (add a new AI package there), then the root `ai` and `llm-agents`
  (which `ai` and `packages` follow, so `update-subflake ai` alone never moves
  it), plus `gitura`, whose input carries the `gitura-*` skills.

`update`, `update-subflake` and `update-ai` commit each subflake lock they
change (`chore: update flake inputs`, inside the submodule, not pushed) before
the root step, so expect unpushed submodule commits afterwards.

## The subflakes stay on their own inputs, not omniflake

Few of the inputs across `flakes/*` are in the omniflake index (lib→`systems`,
niri→`niri-flake`, nixvim→`nixvim`), and adding omniflake to a subflake costs
six lock nodes to remove one, a net loss in each case. Don't "finish the
migration" there. The exception is `ai`, which reaches home-manager through
omniflake so that it carries no home-manager input; the root points it at its
own `omniflake`, so nothing extra is locked.

## Every subflake lints itself

Each has a `treefmt-nix` input and a `treefmt.nix` (deadnix, statix, alejandra)
behind `nix fmt`, plus `checks.<system>.{treefmt,statix}`, the latter catching
repeated keys `statix fix` skips. The root makes each one `follows` its own real
`treefmt-nix`, which is why that input is not in the omniflake mapping:
`follows` cannot target an omniflake pin. A new subflake gets the same
`inputs.treefmt-nix.follows` line in the root.

## A home-manager wrapper must forward `osConfig` explicitly

A wrapper of the form
`{config, lib, pkgs, options, ...}: import ./hm.nix {inherit config lib pkgs options inputs;}`
has an exhaustive forward list, so an `osConfig` the module needs never arrives
and an `osConfig ? {}` fallback inside absorbs the loss in silence: the gate
reads the default and the module stays fully enabled. Check the wrapper before
trusting any gate a subflake home-manager module reads off the NixOS config.
`flakes/dms/flake.nix` names `osConfig` in both lists; how it bit is in
[modules/nixos/desktop/shell.md](../modules/nixos/desktop/shell.md).
