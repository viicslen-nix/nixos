# containers

`modules.containers.settings` is the single place the container engine is
configured. `backend` picks the engine; `nvidiaSupport`, `storageDriver` and
`allowTcpPorts` are engine-agnostic and read by whichever of
`programs.docker` / `programs.podman` is active. Both program modules default
their `enable` to `backend == "<self>"`, so importing both is safe (the `dev`
preset does) and a host flips one option. Don't add a per-engine `enable = true`
or duplicate a knob onto `programs.<engine>`.

Only `networkInterface` stayed per-module, because the value genuinely differs
(`docker0` vs `podman0`).

`storageDriver` defaults to `null` rather than to a driver name because the two
engines spell the same driver differently: docker's `overlay2` is
containers-storage's `overlay`. `null` means "each engine keeps its own
default"; a real value (`"btrfs"` on the two btrfs hosts) is passed through
unchanged, which works because nixpkgs' podman is built against `btrfs-progs`
and so has the btrfs graphdriver compiled in.

The two program modules stay separate rather than becoming one module with a
`backend` option because what's left after hoisting is genuinely disjoint
plumbing: `virtualisation.docker.storageDriver` vs a `storage.conf` table, and
persistence on `/var/lib/docker` + `~/.docker` vs `/var/lib/containers` +
`~/.local/share/containers`.

The podman module leans on `dockerCompat` + `dockerSocket.enable`: that is what
keeps `/var/run/docker.sock` working for traefik, portainer and homarr, which
bind-mount it. Dropping either breaks those three.

`init-container-network` orders after `docker.service` only on the docker
branch — podman is daemonless, so `podman network create` needs nothing
running. An earlier version required a `podman.service`; that unit is
socket-activated and depending on it just started the API for no reason.

Switching a host's `backend` is not a data migration: podman starts from an
empty `/var/lib/containers/storage`, so images, volumes and the `local` network
are all recreated on first boot.

## Writing a container module

The helpers are `inputs.self.lib.containers`: `mkHostOption`, `mkMkcertDomains`,
`mkTraefikLabels` and `idmap`. A container module takes an `inputs` argument and
`inherit`s from it.

- A named volume is written `"name:/path${idmap config}"`, never with a literal
  `:idmap`: Docker rejects that mode and the container never starts.
- `mkTraefikLabels` deliberately omits `--network=local` so a container needing
  other flags first (local-ai's `--device`) can order them: write
  `extraOptions = ["--network=local"] ++ mkTraefikLabels {…};`.
- Label **order** is part of the systemd unit, so if you extend
  `mkTraefikLabels`, append rather than reorder.

## What the docker → podman switch actually broke

Three things surfaced only at runtime on the first podman boot, none of them
visible in an eval:

**Short image names.** Every container whose `image` is a bare name
(`traefik:latest`, `redis:alpine`, `percona/percona-server:latest`) failed with
`short-name … did not resolve to an alias and no unqualified-search registries
are defined`. Docker implies `docker.io`; podman refuses to guess. nixpkgs
defaults `virtualisation.containers.registries.search` to `[]`, so the generated
`registries.conf` had `[[registry]]` blocks but no `unqualified-search-registries`
line. Fixed with one `registries.search` in the podman module rather than
qualifying the image in fifteen container modules — the `ghcr.io/…` ones were
already fine.

**dnsmasq owned :53 on podman's bridge.** The containers with fully-qualified
images got further and then died on `aardvark-dns failed to start: failed to
bind udp listener on 10.89.0.1:53: Address already in use`. The traefik module
runs dnsmasq for the `.test` TLD with no `interface`/`bind-interfaces`, so it
binds `0.0.0.0:53` — every interface, the podman bridge gateway included.
Docker never cared because its embedded DNS lives at `127.0.0.11` *inside* the
container netns; podman's aardvark-dns binds the gateway address on the host.
dnsmasq now binds loopback only, which is all `/etc/resolv.conf` ever pointed
at. Side effect worth knowing: containers now resolve `.test` names, because
aardvark forwards to the host's `127.0.0.1` — that never worked under docker.

**dnsmasq cached tailnet NXDOMAINs from boot.** dnsmasq starts before
tailscaled, so for the first ~15 s its only upstreams are the LAN resolvers,
which answer NXDOMAIN for `*.tailb6b9b6.ts.net`. T3 resumes Claude sessions
right at boot, and their first lookup of `cliproxyapi.tailb6b9b6.ts.net` (the
`ANTHROPIC_BASE_URL`) cached that NXDOMAIN. When tailscale then rewrote
`/etc/dnsmasq-resolv.conf`, dnsmasq picked up `100.100.100.100` but kept the
cached negative answer, so every session spent all 10 retries on `ENOTFOUND`
and failed, about five minutes after a reboot, while `100.100.100.100` answered
fine. `clear-on-reload` flushes the cache whenever the resolv-file is re-read.

**`docker compose` narrates itself.** `dockerCompat` makes `docker` podman, so
`docker compose up` is `podman compose`, which shells out to the real
`docker-compose` and prints `>>>> Executing external compose provider … <<<<`
on every invocation. `containersConf.settings.engine.compose_warning_logs`
silences it; the delegation itself is correct and stays.

The general lesson: a backend swap evaluates clean and fails on first boot.
Check `systemctl --failed` and read one journal per distinct error — there were
two different root causes hiding behind ten failed units.

## Two corrections worth keeping

`virtualisation.containers.storage.settings.storage` is *not* a whole-table
option default you have to restate — nixpkgs sets `driver`, `graphroot` and
`runroot` as three separate `lib.mkDefault`s in its `config`, so defining just
`storage.driver` merges and the other two survive. An earlier version of the
podman module restated all three defensively; it was never needed.

`virtualisation.containers.registries.search` is deprecated (slated for removal
in 26.11) and writes the **v1** `[registries.search] registries = […]` shape.
The module writes the v2 key, `settings.unqualified-search-registries`,
directly. That does discard the option's default `registry` list — but those
entries carry only a `location` and no `insecure`/`blocked`/`mirror`, so they
are inert and losing them changes nothing.

## User namespaces (`settings.userns`)

Rootful podman can still map each container's root onto an unprivileged host
UID range, which recovers most of what rootless was wanted for without splitting
the CLI's namespace from the stack's. `settings.userns = "auto"` turns it on.

It is delivered as `CONTAINERS_CONF_OVERRIDE` on each `podman-<name>.service`
rather than as `virtualisation.containers.containersConf.settings.containers.userns`,
because `/etc/containers/containers.conf` is read by **rootless** podman too —
a global `userns = "auto"` there gives an unprivileged user a degenerate
`0 1 1024` mapping (no subuid range to carve from) and breaks every compose
project they run. Per-unit env keeps the blast radius on the rootful stack.
The mechanism was verified with `CONTAINERS_CONF_OVERRIDE` before being wired
in: it produces the same `not enough unused IDs` failure as an explicit
`--userns=auto`, so the key is genuinely honoured.

`auto` carves from the `containers` user's subuid/subgid allocation, which does
not exist by default — podman fails with `not enough unused IDs in user
namespace`. The podman module creates it at 2000000, clear of the 100000-up
ranges nixpkgs hands per-login-user (neoscode 100000, dostov 231072).

Two containers are excluded automatically, by detecting a `docker.sock` or
`podman.sock` bind mount: **traefik** and **homarr**. A mapped root is not host
root, so it cannot read the root-owned engine socket, and traefik's whole job
here is watching it. Anything else that grows a socket mount is skipped without
further edits.

**Why it stays opt-in.** Turning it on offsets ownership *on disk*.
Demonstrated with an explicit map rather than assumed:

    # file written by a container under --uidmap 0:200000:65536
    in-container owner=0   →   host-namespace owner=200000

    # existing root-owned file, read back from a mapped container
    cannot create /data/rootfile: Permission denied


Every **named** volume on a mapped container therefore carries `:idmap`, which
makes the kernel remap ownership at mount time instead of rewriting it on disk.
Verified against a volume seeded to look like the real ones — a `999:999` file
written before the switch:

    without :idmap   owner=65534:65534   (nobody — the breakage)
    with    :idmap   owner=999:999       + writes succeed
    host-side after  owner=999:999       (unchanged — a remap, not a chown)

So no migration, no `chown -R`, and the data is safe if the setting is ever
turned off again. Under podman, `:idmap` on a container with no user namespace
is an identity map, not an error, so the annotation survives `userns = null`.
Docker is different. It rejects the mode (`invalid mode: idmap`) and the
container never starts, which kept redis, mysql, qdrant and meilisearch down on
`agents`, a Docker host. So the volumes take the suffix from
`lib.containers.idmap config`, which is `":idmap"` on podman and empty on
docker. Docker has no per-container user namespace here, so it needs no remap.

Bind mounts of `/nix/store` paths (buggregator's and qdrant's `config`,
centrifugo's config file) deliberately do **not** get `:idmap`: they are
read-only and world-readable, so a mapped root reads them fine.

## Why the CLI points at the rootful socket

`CONTAINER_HOST`/`DOCKER_HOST` in the podman module aim `podman` and
`docker compose` at the rootful engine. Podman's CLI is rootless by default,
which is a *second* namespace: its own images, volumes and networks, including
its own `local` network on the same 10.89.0.0/24. A compose project started
there is invisible to traefik, which watches the rootful socket — the container
comes up correctly labelled and simply never gets a route.

This was added, reverted, and added back. The revert was right at the time: it
was proposed as "make podman behave like docker", which threw away the rootless
isolation that motivated the switch. What changed is that the isolation now
comes from `settings.userns` — each container's root mapped to its own
unprivileged host range — so pointing the CLI at the rootful engine no longer
costs what it did. Rootless-for-its-own-sake was buying a broken traefik.

The alternative, if rootless compose is ever wanted back, is traefik as a native
NixOS service: it binds 80/443 without lowering
`net.ipv4.ip_unprivileged_port_start`, watches the *rootless* socket with
`providers.docker.usebindportip=true` (needed because the host's route for
10.89.0.0/24 points at the rootful bridge, so a discovered rootless IP is
silently misrouted rather than unreachable), and serves the Nix-declared
services from the file provider instead of labels. Traefik has exactly one
`--providers.docker.endpoint`, so watching both engines at once is not an option.

Consequence worth remembering: these variables are `environment.sessionVariables`,
written to `/etc/set-environment` and sourced by `/etc/profile` — login shells
only. A new terminal tab inherits the old environment; it takes a fresh login.

## Health check intervals

Podman emits a `health_status` event for every check, where docker emits one
only when the status changes. Traefik watches those events and answers each
with a full relist plus an inspect of every container. With 15 worktree apps
checking every 10s and vitess every 5s, that was ~45 API calls per second and
165k journal lines an hour. Keep intervals at 60s or so.

`healthcheck_events = false` in `containers.conf` is not the fix: traefik skips
containers that are still starting, and would never hear that one became
healthy. Podman also ignores compose's `start_interval`, so a routed container
whose first check fails stays unrouted for a whole interval; make the check
itself retry (`curl --retry`). Changing only `--health-interval` with
`podman update` can mangle an exec-form check command, so pass `--health-cmd`
again with it.

## actions-runner

Self-hosted GitHub Actions runners registered to the `FmTod` org, added when
both the GitHub-hosted and Blacksmith budgets ran out. They are the last fallback:
the `mylisterhub-status` Cloudflare Worker checks usage every 15 minutes, and
once a free tier passes 90% it sets the org variables `HOSTED_RUNNER_OVERRIDE`
/ `BLACKSMITH_RUNNER_OVERRIDE` that every FmTod `runs-on` reads, moving jobs
GitHub-hosted → Blacksmith → `mlh-local`. The main-app repo variable
`CI_RUNNER=mlh-local` still forces main-app onto it by hand.

If this host is off while a tier is full, jobs routed to `mlh-local` queue until
it is back.

It is the `myoung34/github-runner` Ubuntu image rather than nixpkgs'
`services.github-runners` (the `programs/github-runner` module) because the
workflows assume an Ubuntu host: `sudo apt-get install`, `setup-php`. A native
NixOS runner fails those steps.

It mounts the rootful podman socket for job `services:` and image builds, so
any workflow in any private FmTod repo is root on this host. That is accepted
because the org's Default runner group excludes public repos; keep it that way. The socket mount also exempts it from
`settings.userns`.

`--network=host` because job services publish their ports on the host and the
steps reach them at `127.0.0.1`. The workflows publish ephemeral host ports
(`- 3306`, not `- 3306:3306`): the dev `mysql` and `redis` containers already
hold the fixed ones. The work dir is bind-mounted at the same path inside and
out because sibling containers resolve job paths on the host.

A job cannot start its own `tailscaled` here (`tailscale/github-action`): the
container has no `/dev/net/tun` or `CAP_NET_ADMIN`. Passing them through would
be worse, because in the host netns a second daemon flushes the host
daemon's `ts-*` netfilter chains and fights it for the 100.64/10 routes. Jobs
already reach the tailnet as this host through its MagicDNS, so the PR-Agent
workflow in `FmTod/workflows` skips the join when the hub name resolves.

Registration reads `RUNNER_TOKEN` from `/var/lib/actions-runner/token.env`
once; the config it produces persists in `/var/lib/actions-runner/config`, so
an expired token is harmless afterwards. Re-registering (after a wipe, or once
GitHub drops a runner offline for ~14 days) is `just register-runner [N]`. The
token is not an agenix secret: it expires an hour after it is issued, so an
encrypted copy would already be dead by the next registration.

`count` runs that many identical containers, since a runner takes one job at a
time. Runner 1 keeps the original unsuffixed names (`actions-runner`,
`/var/lib/actions-runner`, runner name = hostname) so raising `count` doesn't
orphan its registration; runner N is `actions-runner-N` everywhere, and each
registers separately. Each keeps the `--memory` cap, so the caps multiply
with `count`.

Each runner gets its own 8-thread `--cpuset-cpus` slice rather than a
`--cpus` quota. `pest --parallel` without `--processes` starts one worker per
CPU in the process's affinity mask, and a quota leaves that at all 32 host
threads: 32 workers of ~230 MB each overran the 4 GB cap on every Pest job.
`--memory-swap` equals `--memory` because podman's default doubles it into
swap, and three runners pushing jobs into swap thrashed the whole desktop for
minutes before each OOM kill. Now an oversized job dies at once. `count` went
from 3 to 2 on `dostov-dev` for the same reason.

### Repo-scoped runners (`repos`)

`FmTod2` ran out of free GitHub minutes too, but its jobs include production
deploys, so its runner is registered on one repository instead of the org. On
the free plan an org has only the Default runner group, and that is open to
every private repo in `FmTod2` (about 30, one with an outside collaborator).
GitHub enforces the repository scope at registration, with no setting on their
side to keep right. The price is one runner per repo: add `OWNER/REPO` to the
**end** of `repos`, because the position picks the cpuset slice.

They differ from the org runners because nothing in `mylisterhub-cloud-config`
uses `services:` or builds an image:

- No engine socket, so a job is not root on this host, and `settings.userns`
  applies. The config and work bind mounts carry `:idmap` for that. A repo that
  builds images needs `engineRepos` instead.
- The `local` network instead of the host's. The default `podman0` bridge would
  be worse: it is a trusted firewall interface.
- 2 GB instead of 4. Under that cap `ansible-lint`, the heaviest CI step, peaked
  at about 215 MB.

They are named after the repo, not numbered, so that raising `count` cannot
hand one another runner's data directory. `/var/lib/actions-runner-3` still
exists on `dostov-dev`, from when `count` was 3, with an `FmTod` registration
in it.

They pull in `actions-runner-image` from their own side. Listing them in that
unit's `before`/`requiredBy` would change it, and restarting it stops every
runner that requires it, in the middle of whatever job they run. The same goes
for the `Containerfile`: an edit restarts all runners.

The runner outlives its jobs, so whatever a job leaves in `$HOME` is there for
the next one: a second `helm plugin install` fails with `plugin already
exists`, and a kubeconfig in `~/.kube` stays readable. Workflows that run here
should keep both under `$RUNNER_TEMP`, which the runner empties for each job.
`kubectl` and `helm` are not in the image; workflows install them.

Register with `just register-runner OWNER/REPO`.

### Repo-scoped runners with the engine (`engineRepos`)

`mylisterhub-admin-app` builds its image in CI, so its runner gets what the org
runners get: the engine socket, the host network and 4 GB. Everyone who can
push to such a repo is root on this host. That is why it is not an org runner:
`FmTod2` has an outside collaborator with write access to other repos, the two
landing ones included, and those must not be listed here while that is so.

Their cpuset slices come after those of `repos`. Two org runners, one repo and
one engine repo take all 32 threads of `dostov-dev`, so another runner needs a
smaller slice first.
