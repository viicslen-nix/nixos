# CONTEXT

Why `modules.programs.iris` is shaped the way it is — the keybinding split with
atuin and the shell's completion menu, and the settings that are pinned rather than left to
upstream.

## Shells

The module hooks bash, zsh and fish, the shells upstream supports, and leaves
`core.shell` empty so iris wraps whichever one sourced it. It used to target
nushell through a local 1,200-line adapter patch; upstream gave up on nushell
(versenilvis/iris#97), the patch stopped applying after 0.6.3 while nothing
built iris, and it was dropped at 0.8.2. That patch also carried the
empty-prompt passthrough and overlay-placement fixes, so behaviour below that
leaned on them may differ upstream. It is in git history (`flakes/packages`,
`by-name/iris/nushell-adapter.patch`) if nushell support is ever wanted again.

The init goes in with `mkAfter`: it wraps the shell, so every other
integration must already be set up.

## Who gets which key

IRIS is a PTY wrapper holding the terminal in raw mode, so it sees every
keystroke *before* the shell does. Whatever it binds is taken outright from
the shell's line editor, and therefore from atuin and any completion menu. There is no sharing a key; the only
question is who gets it.

iris is the thing you touch on every keystroke, so it keeps its stock bindings
— tab, shift+tab, up, down, right, ctrl+r. atuin gives up ctrl+r
(`--disable-ctrl-r`) and keeps the up arrow, which reached it while the patch made iris decline
navigation on an empty prompt — unverified upstream. The split
ends up clean:

    empty prompt + up   -> atuin search
    menu open + up/down -> iris moves the selection
    ctrl+r              -> iris spec/history mode toggle
    tab                 -> iris accepts (the shell loses its menu)

The bindings are spelled out in `defaultSettings` rather than left implicit, so
a future upstream default change cannot silently move them.

Tab costs the shell its own completion menu. To hand Tab back and run iris as a passive overlay, set
`settings.keybindings.select = "none"` and accept with the right arrow instead.

## Pinned settings

- `core.mode = "spec"`, not `"last"`. `"last"` restores the previous mode from
  `~/.local/share/iris/state.toml`, and landing in history mode makes every
  up/down overwrite the command line instead of moving a selection — correct
  for history mode, baffling as a default you did not ask for. ctrl+r still
  toggles within a session.
- `core.atuin-history = 1` reads atuin's `history.db` instead of the shell's
  own history file. iris' default path is `$XDG_DATA_HOME/atuin/history.db`, which
  is where the atuin module already puts it, so no `atuin-db-path` is needed.
- `updater.check-on-startup = false` / `auto-update = 0`: Nix owns the binary,
  the self-updater would try to overwrite the store path, and `iris update`
  shells out to `curl … | sh`.
