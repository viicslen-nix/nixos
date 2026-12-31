# CONTEXT

What holds for every module under `modules/{nixos,home-manager}`. How they are
discovered and exposed is in [parts.md](../parts.md), under `modules.nix`.

## Option helpers come from the ordinary `lib`

`parts/hosts.nix` extends `lib` with the lib subflake's `options`, so every
NixOS and home-manager module reaches `mkEnabledOption` / `mkDefaultAttrs` /
`mkDefaultRecursive` through its `lib` argument: no `inputs` arg, no
`with inputs.self.lib;` preamble. Write
`enable = mkEnabledOption (mdDoc name);`, never
`mkEnableOption … // {default = true;}`.

The other helpers (`persistence`, `containers`, …) need an `inputs` argument and
an `inherit (inputs.self.lib.<x>) …`.

## `mkIf false` is still a definition

A home-manager module that writes `programs.niri.settings.… = mkIf cond {…}`
fails on a host where the niri module is not imported at all (`wsl`), with
`The option … programs.niri does not exist`: the module system rejects the
*path* before it looks at the condition, and a `mkIf (options.programs ? niri)`
wrapper is no different. Gate on option existence with
`optionalAttrs (options.programs ? niri) {…}` as a separate `mkMerge` element,
which removes the path entirely. The shell modules (`caelestia`, `exo`,
`noctalia`) and `t3code` (in the `ai` subflake, which also gates impermanence and
webapps this way) do this.
