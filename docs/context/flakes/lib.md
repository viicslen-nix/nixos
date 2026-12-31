# CONTEXT

`flakes/lib` as this repo uses it. What each helper does is in the subflake's
own [README.md](../../../flakes/lib/README.md) and in comments beside the code.

## Reaching it

In modules it is `inputs.self.lib`. From a `parts/` module use
`inputs.viicslen-lib.lib` instead, since `parts/lib.nix` is what defines
`self.lib`. The option helpers (`mkEnabledOption`, …) need neither: they are in
every module's `lib` ([modules/README.md](../modules/README.md)).

Its `overlays.default`, applied in `base`, adds `pkgs.mkWebApp {name; url; …}`, a
chromeless browser window plus desktop entry, `.override`-able like a
derivation; `mkWebApp pkgs {…}` is the same without the overlay.

`hosts.nix` and `modules.nix` have **no callers in this repo**: `parts/` and
`discovery.nix` do that work now. `umport` has exactly one: `flake.nix` imports
`parts/` with it (`recursive = false`).

## Adding a helper

Wire it into `flakes/lib/flake.nix`, where the flake output is assembled inline.
A helper left out of it fails as `attribute '<name>' missing`. A new option
helper reaches modules only once it is in `options.nix` **and** the subflake is
committed.

`just update-subflake lib` bumps the subflake's own nixpkgs pin, which is inert
here because the root `follows` it. Only `systems` reaches the root lock, and
the recipe's second step does not carry it: run `just update-input viicslen-lib`.

## Skill helpers (`skills.nix`)

`inputs.self.lib.skills.<x>`: `mkSkillAttrSet` / `mkMarkdownAttrSet` (local
directory → attrset), `fromInput` (coerce `"${input}/sub"` back to a real path),
`selectFromInput` (many subpaths of an input at once, keyed by basename; the
caller states the layout, so it works against any upstream repo), and
`patchSkill src subs`. Using them is covered in [ai.md](ai.md).

## Container helpers (`containers.nix`)

`inputs.self.lib.containers`: `mkHostOption`, `mkMkcertDomains`,
`mkTraefikLabels` and `idmap`. The rules for using them are in
[modules/nixos/containers/README.md](../modules/nixos/containers/README.md).
