# CONTEXT

The `dev` preset: general coding tools, on every host that writes code. It
holds what is not tied to an employer, so `work` keeps only employer access and
`personal` only your own apps. A personal-only dev box is `base` + `dev` +
`personal`.

## What lives here

- `default.nix`: what needs the system. The container engines and the local
  service stack (Traefik, MySQL, Redis, …), corepack, the mkcert program, the
  `*.local` loopback names, the ports those services open, and
  `permittedInsecurePackages` (`useGlobalPkgs` ignores the home-manager one).
  vitess is not here: only `dostov-dev` imports it.
- `home.nix`: everything else, as `home.packages` grouped under comment
  headers, plus zed, t3code, hunk, k9s/krr, the kubectl and sail aliases and
  the intelephense licence, and `~/Projects/AGENTS.md` (from
  `projects-AGENTS.md`), the agent guide to the checkout and worktree layout.
  The AI harnesses are the `ai` preset's, which
  `default.nix` imports.

A package a module already installs is not listed here too: `vscode-fhs` is
`users/neoscode`'s `defaults.editor`, `gh` is `programs.gh`, `hunk` is
`programs.hunk`, `lazygit` is `programs.lazygit`, `antigravity-cli` is
`programs.antigravity-cli`, `meld` is the jujutsu module's.
`just inventory --dupes` shows any that creep back.

## `home.packages` is not `systemPackages`

The system profile is built with `ignoreCollisions`, so two packages shipping
the same file never failed: one silently won. home-manager's `home.path` is a
plain `buildEnv`, and the same pair fails the build there. Moving a package from
`systemPackages` to `home.packages` therefore needs a collision check, not just
an eval. That is why only `gcc13` is listed: base's default `gcc` and work's
`gcc13` both ship `bin/gcc`, and gcc 13 was the one that won in the system
profile.

## diffbandit sits beside hunk and meld

hunk stays git's pager and meld jujutsu's default editor. diffbandit is what
`git difftool`, `git mergetool` and lazygit's diff pane use, and jj reaches it
with `--tool diffbandit`.

Upstream's README sets `mergetool.diffbandit.trustExitCode = true`. Don't: in
0.3.0, quitting with the conflict unresolved exits 0, so git stages the file as
resolved. Without it git sees the file is unchanged and asks. jj makes that
check itself.

lazygit gets `--cells` because 0.3.0 sends its Kitty graphics to the pty lazygit
gives the pager, where they show up as text. Upstream fixed this after 0.3.0
(`05c6688fa2`), so the flag can go with the next release. The README on `main`
also documents themes, `config.toml` and shell completions that 0.3.0 lacks.

## t3code

The module comes from the `ai` subflake (`homeManagerModules.t3code`). Its
package is overridden to `t3code.nightly` from `flakes/packages`, which is both
the served instance and the desktop app.

`stateDir` is set to `$XDG_DATA_HOME/t3code` instead of the module's `~/.t3`
default, to keep the dotdir out of `$HOME`. Changing it does not move anything:
the next start opens an empty home, the T3 Connect login is missing, and the
tunnel stays offline while the service still reports healthy. Moving the data
also means rewriting the absolute paths the server stores (`statev2.sqlite`:
`workspace_root`, `worktree_path` and the event/projection payload JSON), running
`git worktree repair` from each origin repo, adding `../` to the relative
`gitdir:` of every submodule inside a moved worktree, and renaming the
`~/.config/claude/projects/-home-<user>--t3-*` session dirs to the new encoded
cwd, or Claude sessions stop resuming. The move to the XDG path was done on
2026-10-30.

## Commit signing from a key file

git and jujutsu sign with plain `ssh-keygen` from
`/run/agenix/git-signing-key`, the private half of the shell profile's
`git-signing-key.pub`, exported from 1Password. It used to go through
`op-ssh-sign`, which asks the 1Password GUI to approve each signature on the
machine's own screen; over SSH, or on the headless `agents` host, nobody can,
so commits hung. GitHub sees the same key, so commits stay "Verified".

It lives here, not in the 1Password module, because headless dev hosts have no
1Password. A host without `dev` (the handheld) does not sign at all. Only
signing moved: SSH auth still goes through the 1Password agent where there is
one, so a push over SSH still waits for an approval.

The cost: anything running as the user can sign as them without asking. The
key must be OpenSSH format (`op read "…/private key?ssh-format=openssh"`), or
`ssh-keygen -Y sign` rejects it.

## gitura's MCP goes to the hosted server, through the bridge

gitura runs as a server build on Laravel Cloud (https://gitura.neoscode.com),
one inbox, review list and grill list for every workstation and agent.
Agents reach it through `gitura mcp --server <url>`, the remote bridge, rather
than Bifrost or a direct HTTP backend. The server never reads a host's files
or runs anything on it: the bridge reads `html_path`/`tour_path` on the
agent's machine and sends their content, and it keeps an inbox item's
`reply_command` locally (`~/.local/state/gitura/bridge/`) and runs it when the
answer arrives. Connected directly, all three are refused. A reply command runs
in the gateway's environment, whose `PATH` includes the user profile.

The `gitura inbox` CLI used to write only to the desktop app's own database,
so scheduled agents that posted with it filled an inbox nobody opened while
the server's stayed empty. It now follows `GITURA_SERVER`, which this preset
sets, and reuses the bridge's sign-in and reply state, so a CLI post and an
MCP post land in the same place; `gitura inbox --local` reaches the desktop
app's database on purpose.

The gateway does not forward `WAYLAND_DISPLAY` and does not journal backend
stderr, so the bridge can neither open a browser nor show its link. Sign each
host in once from a terminal; until then the gateway restarts the backend
about every 40 s, and the next restart after the sign-in comes up on its own:

- desktop hosts: `gitura mcp login --server https://gitura.neoscode.com`
  (kept in gnome-keyring, which the gateway reaches through the forwarded
  `XDG_RUNTIME_DIR`);
- `agents`: `ssh -L 8765:127.0.0.1:8765 agents`, then in that session
  `gitura mcp login --server https://gitura.neoscode.com --callback-port 8765`;
- `wsl`: the same command in WSL, with no tunnel, since the Windows browser
  reaches WSL's localhost.

With no Secret Service (`agents`, `wsl`) the sign-in goes to a 0600 file in
`~/.local/state/gitura/`, which every later bridge finds on its own. A desktop
host signed in over SSH still lands in its gnome-keyring while its desktop
session is up. Each `login` run prints its own link and listens only while it
runs, so open the newest link, in the browser on the machine that holds the
`ssh -L`; an older run's link lands on a closed port (`ERR_CONNECTION_REFUSED`).

Headless hosts install gitura's `bridge` package instead of `default`: an
18 MiB static binary that runs only the bridge, against 1.2 GiB of GTK4 and
WebKitGTK for the desktop app. Desktop hosts keep the app for `wt review`,
which reviews local changes the server cannot see. The skills come from the
same `gitura` input as the package, so the two move together.
