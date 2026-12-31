# CONTEXT

`agents` is a headless Proxmox LXC for running AI agents, driven from T3 Code
on the workstations. It is a real NixOS host (`base` + `dev` + `work` + `personal`) and
replaced `openclaw`, a Debian container that got a standalone home-manager
profile pushed to it from a workstation.

## How it updates

It pulls its own config from GitHub: `system.autoUpgrade` runs nightly against
`git+https://github.com/viicslen-nix/nixos#agents`, and `nh os switch` on the
box uses the same ref. Only pushed commits reach it, submodule commits
included.

The ref must be `git+https://`. `github:` fetches a tarball without
submodules, so every `path:./flakes/*` input comes up empty. The private
`work`/`homelab` inputs are fetched with base's agenix GitHub token, so the
box only updates once it can decrypt secrets.

The box evaluates `base + dev + work + personal` itself, which is why it gets more memory
than its idle load needs.

It also builds what no cache has, the patched `t3code.nightly` above all. With
the default `max-jobs = 4` that vite build shared the container's 8G with
other builds, and the kernel OOM-killed it (`exit code 137`, 2026-12-10). The
host keeps `max-jobs = 1`; the nightly `autoUpgrade` would hit the same wall.

## First boot

The container is created from this host's own image. The stock tarball's xz
pass takes far longer than the rest of the build, so recompress with zstd,
which `pct create` also reads:

```bash
nix build --impure -o /tmp/agents-tarball --expr 'let c = (builtins.getFlake "git+file:///etc/nixos?submodules=1").nixosConfigurations.agents; in c.config.system.build.tarball.override { compressCommand = "zstd -T3 -3"; compressionExtension = ".zst"; extraInputs = [c.pkgs.zstd]; }'
```

`proxmox-lxc.nix` hands networking to networkd (DHCP from Proxmox), so the
`core.network` NetworkManager is forced off. The container needs TUN for
tailscaled, `nesting`/`keyctl` for Docker, and `fuse` for envfs.
envfs also sets its own fd limit to 1048576, above an unprivileged
container's hard limit, so the container config needs
`lxc.prlimit.nofile: 1048576` or `/bin` and `/usr/bin` never mount.

## agent-desktop without a GPU

`personal` turns agent-desktop on only for desktop hosts, so `home.nix`
enables it here by hand. The container has no `/dev/dri` and no Mesa driver;
a headless sway still runs because wlroots falls back to its software
(pixman) renderer after logging `drmGetDevices2 failed`, which is harmless.
Watching one means tunnelling its loopback wayvnc port (5960 and up) over SSH
to a workstation's VNC viewer.

## Hand-made state

None of this is declarative; redo it on a rebuilt container.

- `/home/neoscode/.ssh/agenix-pq`: the portable agenix key every secret is
  encrypted to. Nothing decrypts until it is there.
- An on-disk `/bin/sh` → `/nix/var/nix/profiles/system/sw/bin/sh`, under
  the envfs mount. `/sbin/init` is a `#!/bin/sh` script, and NixOS's `binsh`
  activation writes through envfs, so without it a cold boot fails with
  `Failed to exec "/sbin/init"`.
- The `tailscale up --ssh` login.
- `t3 connect link` as `neoscode`, which registers the server with T3 Connect;
  the authorization lives in the T3 Code state dir.
- `gh auth login -h github.com --insecure-storage` as `neoscode`. On the
  workstations gh keeps its token in GNOME Keyring, which the compositor
  starts and login unlocks; this box has neither, so the token goes in a
  plaintext `~/.config/gh/hosts.yml` (0600). That is why `home.nix` unsets
  `modules.programs.gh.user`: with it set, home-manager links `hosts.yml` read-only
  into the store and gh cannot write the token. git (and T3's clone and PR
  tools) authenticate through gh's credential helper.
- `~/.config/docker/config.json` with an empty `https://index.docker.io/v1/`
  entry under `auths` (0600). Without a config there, the Docker CLI picks
  `docker-credential-secretservice`, which has no keyring on this box, and even
  public pulls fail with `error getting credentials`. It must be in
  `$DOCKER_CONFIG`, not `~/.docker`.
