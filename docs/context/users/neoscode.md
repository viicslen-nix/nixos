# CONTEXT

The `neoscode` home-manager user. Covers what belongs in this file at all, the
ssh ControlMaster keep-file and the Wayland re-attachment prelude in the shell
configs.

## Every host loads this file

It is applied to headless `wsl` and the base+desktop handheld alike, so only
identity and shell-level config sit here unconditionally. Coding items
(intelephense licence, kubectl/sail/deployer aliases) live in the `dev`
preset's `home.nix`, the cloudflared `ProxyCommand` in `work`'s. GUI items stay here but are gated on
`osConfig.modules.presets.desktop.enable`: the `defaults` slots, the 1Password
autostart, and the ghostty/wezterm/vivaldi `enable`s. The imports themselves
cannot be conditional, so the gate is on each module's `enable`.

## `.ssh/controlmasters/.keep`

ssh refuses to open a control socket if the `ControlPath` directory is missing,
which breaks any host using `ControlMaster`. The empty keep-file exists only so
the directory does; it pairs with the `ControlPath` declaration in
`programs.ssh.settings`.

## `reattachWayland`

Superset builds its PTY env from a scrubbed login-shell snapshot, which carries
no `WAYLAND_DISPLAY` — so `wl-copy`/`wl-paste`, and with them Claude Code's image
paste, have no compositor to talk to. The prelude points them back at the
session socket when one exists.

## zsh options under Claude Code

When `$CLAUDECODE` is set, zsh switches to bash-like word splitting and
globbing (`NO_NOMATCH NO_EQUALS SH_WORD_SPLIT`) so that agent-written commands
behave the way they would in bash. Only zsh gets the line, because `setopt` is
zsh-only and bash already behaves this way by default.

It also drops every alias there. Claude Code copies them into its shell, where
`ss` started `sesh-sessions` instead of listing sockets, so a port check
reported a busy port as free, and a helper function named `s` or `c` failed to
parse. `mkAfter` puts the line below home-manager's alias block. A tmux server
that Claude Code starts passes `$CLAUDECODE` on to every later pane, so the
line runs only when stdout is not a terminal, which holds for the shell Claude
Code copies its environment from.
