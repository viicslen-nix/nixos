# CONTEXT

The story behind decisions at the root of this repo — the things a diff does
not explain — and the gotchas of its files: `flake.nix`, `flake.lock`,
`caches.nix` and the `Justfile`. Rules for every task live in
[AGENTS.md](../../AGENTS.md). Which pins hosts build, and the update recipes, are
in [flakes/README.md](flakes/README.md).

## An index entry can freeze, and bumping omniflake won't unstick it

`llm-agents-nix` sat on one rev across four consecutive `Update index` commits
while upstream shipped several package bumps a day. `just update-input
omniflake` was a no-op for it. Check before assuming a stale dependency is your
lock's fault — no fetch, no eval:

```bash
curl -sL "https://raw.githubusercontent.com/fzakaria/omniflake/$(jq -r .nodes.omniflake.locked.rev flake.lock)/index.json" \
  | jq '."<attr>".locked'
```

The fix is to make it a real input again, which is what `llm-agents` now is.
Two things learned doing it:

- **Don't hand-pin its nixpkgs to hold onto the upstream cache.** An input you
  say nothing about is locked from the *dependency's own* `flake.lock`, and
  `nix flake update <x>` re-reads that lock, so the author's rev tracks itself.
  Verified bare and with a sibling `follows`, at first lock and across an
  update. The forward jump described below under "Removing an
  `inputs.<x>.nixpkgs.follows` does not restore the old pin" is specific to
  *removing* an override that was already locked.
- **Restore the loader's `systems = systems-linux`**, as
  `inputs.<x>.inputs.systems.follows = "systems-linux"`. Coming out of the
  index loses it.

Verify with store paths: `packages.x86_64-linux.<pkg>.outPath` through
`github:<owner>/<repo>/<rev>` must equal the one through
`(builtins.getFlake "git+file:///etc/nixos?submodules=1").inputs.<x>`, then
`nix path-info --store <cache> <path>` to confirm the cache has it.

## `flake.nix` — the omniflake wiring

[omniflake](https://github.com/fzakaria/omniflake) is ~12k pinned flakes behind
one input. The `mapping` in `outputs` names the 19 dependencies that come from
its `index.json` rather than `flake.lock`, fetched lazily at evaluation.

The plumbing lives in `flakes/lib/omni.nix` (`inputs.viicslen-lib.lib.omni`),
which exports exactly one function: `mkInputs` takes the mapping, the override
policy and `ownNixpkgs`, builds both loaders internally and resolves the lot. So
`flake.nix` holds only data, the policy and the list, and no loader plumbing;
keep it that way. The result is merged into `inputs` before `mkFlake`, so
`inputs.<name>` and `pkgs.inputs.<name>` are unchanged everywhere else and
`nix.registry` still lists them (omniflake's loader sets `_type = "flake"`).

Consequences:

- `just update-input omniflake` bumps all 19 at once. home-manager is one of
  them, so an HM bump is now an omniflake bump.
- `just update-input disko` no longer resolves, and `nix flake metadata` will not
  show them.
- `mapping` is local input name -> index attribute; the two sides differ because
  the index keys on the *repository* name (`git-hooks` is `git-hooks-nix`). Find
  the right-hand side with `just omniflake-search <term>`. `stylix` keeps its
  name but the index holds `nix-community/stylix`, the repo `danth/stylix` was
  transferred to: same project, not a fork.

Unification is by input *name* at every depth, which is where the old `follows`
lines went, including `systems = systems-linux`, so the darwin-stripping
workaround reaches every indexed flake. `ownNixpkgs` comes from `caches.nix`:
declaring a cache there is what routes its flakes off the unified nixpkgs, so
nothing has to name them a second time.

An input stays real when something must `follows` it (`nixpkgs`,
`systems-linux`, `treefmt-nix`), when it bootstraps `mkFlake` (`flake-parts`),
when it is `flake = false` (the index holds flakes only), or when it simply is
not indexed.

### home-manager unifies by self-reference

The override policy is a function of the loader it builds and passes
`inherit (flakes) home-manager`, so plasma-manager, agenix and zen-browser all
reach the one copy without home-manager being an input. It terminates because
overrides apply to a flake's *inputs*, never to the flake being loaded: the same
shape as omniflake's own `lib.unifyAll`. This was only possible after dropping
the dead `home-manager` input from `flakes/zed` (declared, never read), which was
the last `follows` line pointing at it. Verified: one rev across
ours/plasma/agenix/zen.

## Unifying nixpkgs silently voids an upstream's binary cache

omniflake's `foundations` replaces nixpkgs in every indexed subflake at every
depth, so a flake whose author publishes prebuilt artifacts no longer evaluates
to the paths that cache holds: the substituter is queried, misses, and nix builds
from source with no diagnostic beyond a long build.

`omni.mkInputs`'s `ownNixpkgs` argument is the escape hatch: those index
attributes resolve through a second loader with nixpkgs dropped from the override
set, so they keep their author's pin, and still share the one home-manager.
Declare it on the matching cache entry in `caches.nix`, not in `flake.nix`; the
routing is derived. Unpinning costs a second copy of nixpkgs in the eval and in
that package's runtime closure, so it only pays when the upstream cache is
actually configured. Otherwise it buys nothing.

The one user today is `lantian` → `nix-cachyos-kernel`: xddxdd publishes the
CachyOS kernels to that attic, and unifying nixpkgs moved the path off it, so
every rebuild compiled a kernel. Its `overlays.pinned` does **not** protect you:
it reads `self.legacyPackages`, which omniflake had already rebuilt against our
nixpkgs.

Diagnose by comparing store paths, never by reading nix.conf: eval the package
both ways (`nix eval github:<owner>/<repo>/<rev>#packages.x86_64-linux.<pkg>.outPath`
vs the same attr through a host config) and check the upstream one with
`nix path-info --store <cache> <path>`.

## Removing an `inputs.<x>.nixpkgs.follows` does not restore the old pin

`nix flake lock` re-resolves that input from its `original`, a floating branch or
channel URL, so dropping a follows moves the dependency *forward*, often past
what its author tested or its cache was built against. Bit twice here (`tuicr`,
`ghostty`).

To put one back exactly, use
`nix flake lock --override-input <x>/nixpkgs <the locked url/rev from git>`; that
writes a node with `lastModified` 1980 and no `rev`, so restore those two fields
with `jq` if you want the lock byte-faithful. Verify with the *store path*, not
the lock: it must match what the cache has.

When you want the *author's* pin instead, follow the lock with
`nix flake update <x>`: re-locking the input itself copies its own `flake.lock`
for the transitive nixpkgs (opencode v1 got `9dd5558` that way after
`nix flake lock` had floated it to that day's unstable).

## Never give fetchurl a browser User-Agent

crates.io once 403'd nix's UA from this host (`cannot download download-<crate>
from any mirror` on any Rust cargo re-vendor), and the fix was
`NIX_CURL_FLAGS = "-A Mozilla/5.0"` on the nix-daemon: fetchurl lists it in
`impureEnvVars` and appends it after its own `--user-agent`. That UA trips the
Anubis bot wall on `gitlab.freedesktop.org`: fetches get a 7 KB HTML challenge
page and die on `tar: This does not look like a tar archive` (grim, from the
wayland overlay). A non-browser UA passes Anubis, and by 2026-09 crates.io
answered nix's own UA normally again, so the override is gone.

If crates.io 403s again, set a *non-Mozilla* UA there (no spaces: the builder
word-splits `$NIX_CURL_FLAGS`), and test both hosts with `curl -A` first.

## Comparing whether a refactor changed behaviour

Everything embeds the flake's own hash. `nix.registry` maps every flake input
except `work`, `self` included, so `/etc/nix/path/*` and `nix/registry.json`
contain the flake source path, and `containers/{qdrant,buggregator}` mount
`${./config}`. Any file edit therefore changes the toplevel `drvPath`. To check a
refactor is behaviour-preserving compare the **`system-path` derivation**, the
`/etc` entry names, and the systemd unit names, not the toplevel hash.

## `flake.nix` — inputs deliberately left off our nixpkgs

- **llm-agents** — the agent CLIs (codex, claude-code, copilot-cli,
  antigravity, t3code, …). Leaving `nixpkgs` un-overridden locks it from
  llm-agents' own `flake.lock`, which is what keeps `cache.numtide.com`
  hitting.
- **ghostty** — `ghostty.cachix.org` is a configured substituter, and its
  builds are keyed to the nixpkgs ghostty pins. Ours matches it today only by
  coincidence (one day apart), so following would turn every future ghostty
  into a from-source zig build. Costs 7 lock nodes.
- **tuicr** — pinning it to ours forces a cargo re-vendor, and when this was
  decided crates.io 403'd nix's curl User-Agent from here, so the rebuild died
  on `cannot download download-adler2-2.0.1 from any mirror`. That 403 was gone
  by 2026-09, so the pin may no longer be needed. Costs 7 lock nodes.
- **dms** — upstream builds with `go_1_${minor}` taken from `core/go.mod`, and
  on 2026-10-26 it required go 1.27.3 while our nixpkgs had 1.27.1. The whole
  subflake (quickshell, greeter, pinentry included) therefore follows
  `nixpkgs-unstable`, an input `pkgs.unstable` already pulls in. That alone
  does nothing for the shell itself: upstream's modules build `dms-shell` from
  the *host* `pkgs`, so `flakes/dms` sets both modules' `package` to
  `inputs.dms.packages.<system>.dms-shell`, the flake's own build. When dms needs
  a newer go, `just update-input nixpkgs-unstable`. Once our nixpkgs catches
  up, following `nixpkgs` again drops the second nixpkgs instance.
- **nixvim** — its plugins track the newest Neovim: on 2026-12-24 tabnv and
  worktrees.nvim both broke on 0.12.7 while the system's nixpkgs predated
  0.13.0. Its own pin moves Neovim without moving the system. Bump it with
  `just update-subflake nixvim`. The plugins from `packages` are still built
  with the system's nixpkgs. Once that carries 0.13, following `nixpkgs` again
  drops the duplicate closure.

## `flake.nix` — other input notes

- **ai** follows this flake's `omniflake`, `packages`, `llm-agents` and
  `viicslen-lib` so nothing is locked twice. It absorbed the old `opencode`
  subflake, and it owns `mattpocock-skills` now — bump the skills with
  `just update-subflake ai`, not an `update-input` here.
- **systems-linux** is the linux-only systems list, used to strip
  `x86_64-darwin` from transitive flake-parts flakes (nixpkgs 26.11 throws when
  its darwin set is evaluated).

## `Justfile` — subflake locks are committed before the root re-lock

On 2026-12-17, `just update-subflake ai` updated `flakes/ai/flake.lock`
(opencode `f7fc66e` → `81e0162`), then the root `nix flake update ai`
copied `f7fc66e`, the pin in the submodule's committed lock. The update was
uncommitted at the time. Committing it and re-running the root step copied
`81e0162`. That run also fetched the ai repo's recorded commit from GitHub.

The cause was not pinned down. Afterwards, re-locking with
`--output-lock-file` read the uncommitted lock every time. That held for both
`.` and `path:.`, and for a submodule HEAD both equal to and ahead of the
commit the root records. A switch to `path:.` therefore had nothing to
prove it fixed. Committing makes the committed and working-tree locks
identical, so either source gives the same pins. That is what the private
`lock-subflake` recipe does for `update`, `update-ai` and `update-subflake`.

## `Justfile` — `deploy-all` builds once, then hands nh store paths

`nh os` builds one system per call (`-H`), so looping `just deploy` built the
hosts one after another, never in parallel.
`deploy-all` instead builds every toplevel in a single `nh os build`: the first
host is nh's own installable, the rest ride along as extra `nix build` arguments
after `--`. It is not `nom build` because nh renders with its built-in `rom`, so
nom's output looked different from `just upgrade`. The recipe then passes
each out-link to `nh os <cmd>` as a store-path installable: nh skips eval and
build but still copies, shows the dix diff, asks, and activates. nix names the
links `sys`, `sys-1`, … in installable order (a toplevel has only `out`), which
is how the loop maps them back to hosts. Remote diffs need `dix` on the target
unless both closures are in the local store, hence `dix` in `base`.

## `flake.nix` — the `parts/` auto-import

The root flake is a [flake-parts](https://flake.parts) flake: `flake.nix` only
declares inputs. Every file under `./parts` is a flake-parts module and is picked
up automatically (`vlib.umport { path = ./parts; recursive = false; }`) — drop a
new file in to add a concern, no wiring needed. Non-recursive on purpose, but a
*subdirectory* of `parts/` is still imported, as a whole: flake-parts resolves
its `default.nix` (`parts/inventory/`), and nothing walks it file by file.

## `flake.nix` — the generated `nixConfig` block

nix cannot evaluate this block: a flake config value must be a *syntactic* list
of *syntactic* strings (`Value::isTrivial` forces only
`ExprAttrs`/`ExprLambda`/`ExprList`, so `map …`/`import …` stay thunks, and the
list branch then requires every element to already be `nString`). A `let … in`
there fails with `expected a set but got a thunk`, and even a literal set with a
computed value fails with `flake configuration setting 'extra-substituters' is a
thunk`. So it is generated from `caches.nix` by `just sync-caches`, spliced
between the `# BEGIN generated` / `# END generated` markers: edit `caches.nix`
and re-run rather than touching the block. `caches.nix` asserts the two match and
fails the eval with the missing URLs when they don't.

`nixConfig` is also *ignored* unless the caller passes `--accept-flake-config`
(it warns `ignoring untrusted flake configuration setting` even for a user in
`trusted-users`, and `accept-flake-config` defaults to false). Turning that on
globally would let any flake you build add its own substituters *and* trusted
keys, so don't. The presets are what configure the hosts here; the block is for
building this flake on a machine that has not been rebuilt yet.

## `caches.nix`

Single source of truth for the extra binary caches this repo trusts.

**To add one**, add an entry here (`url`, `key`, `scope`, optional
`ownNixpkgs`), never in a preset, then run `just sync-caches`, or every eval
fails the drift check. The cache is not in the running daemon's `nix.conf` until
a rebuild, so the first rebuild that needs it passes
`--option extra-substituters <url> --option extra-trusted-public-keys <key>`.
`enabled = false` on an entry takes a dead cache out of every substituter list
without dropping its `ownNixpkgs` routing (deleting the entry would).

niri's cache is not here: niri-flake's own NixOS module adds `niri.cachix.org`
(`niri-flake.cache.enable`), so it appears in the merged `nix.conf` too.

Three things read the table:

1. `presets/{base,desktop}` — `nix.settings.substituters` and
   `trusted-public-keys`, split by `scope` (`caches.substituters <scope>` /
   `caches.trustedKeys <scope>`).
2. `flake.nix` — `ownNixpkgs` names the omniflake index attributes that must
   keep their author's nixpkgs pin, because unifying nixpkgs changes the
   derivation hash and voids exactly the cache listed here. Adding a name there
   is all it takes; the loader routing is derived from it.
3. `flake.nix`'s `nixConfig` — generated by `just sync-caches`, because nix
   refuses to evaluate a computed flake config value. `drift` at the bottom
   fails the eval when that generated block is stale.

`scope` is `"base"` (every host, including headless/WSL) or `"desktop"`
(graphical hosts only — see the desktop preset). `"desktop"` is what keeps the
bleeding-edge `nixpkgs-wayland` cache and its overlay off headless/WSL hosts:
don't promote one to `"base"` or they recompile the whole Wayland closure.

`checkDrift = false` skips the `flake.nix` consistency assertion. Only the
generator that *fixes* the drift passes it — otherwise `just sync-caches` would
be blocked by the very error it exists to clear.

`nixConfigBlock` renders the literal nix.conf-shaped text that `just
sync-caches` splices between the markers there. `drift` names anything this
table has that `flake.nix`'s text does not, so the copy cannot rot silently.
`readFile` on a sibling path is plain text — no IFD, and no cycle, since it
never evaluates `flake.nix`.
