# CONTEXT

The `ai` subflake from this repo's side: getting skills in, wiring MCP backends
from the presets, and what writes Claude Code's files. The subflake's own rules
are in [`flakes/ai/AGENTS.md`](../../../flakes/ai/AGENTS.md) (skill patching and
renames, namespaces, wiring an integration), and its story in
`flakes/ai/docs/context/`. **Read `flakes/ai/AGENTS.md` before editing anything
under `flakes/ai`.**

Reach its modules as `inputs.ai.homeManagerModules.<x>` /
`inputs.ai.nixosModules.opencode-web`. They take **`aiInputs`**, not `inputs`:
home-manager `extraSpecialArgs` outranks `_module.args`, so a module asking for
`inputs` gets the consumer's set instead of the flake's own.

## Adding upstream skills: input or vendored

Upstream "`claude plugin install`" / "`npx skills add`" instructions are not the
way here: both write into Nix-owned files.

**Small, skill-only repos ride as a `flake = false` input** of the ai subflake
(`mattpocock-skills`, `typesafe-skills`, `tstack-skills`), bumped with `just
update-subflake ai`. Adding one also needs the root to re-lock it: `nix flake
update ai`, after checking the other `ai` pins have not drifted
([README.md](README.md)).

**Repos that carry a lot of non-skill weight are vendored.** There is no sparse
fetch for a non-flake input, so an input would copy the whole thing into the
store (effective-html is 22M for 148K of skills). The recipes live in
`flakes/ai/Justfile`; the root only aliases them.

- `just vendor-skills <owner/repo> [skill|--all]` shells out to `gh skill install
  --dir` (preview command, `gh skill`/`gh skills`). Naming a skill (or its
  in-repo path) takes just that one, `--all` takes the collection, neither
  prompts. `gh` allows only one name per run and rejects `--all` beside it, so a
  subset means repeating the recipe. It drops them in
  `flakes/ai/content/skills/`, inside the submodule, so `git add` and commit
  happen there, not in the root.
- A collection only one `modules.programs.ai` integration should install goes in
  `content/integrations/skills/<name>/` instead, via `just
  vendor-integration-skills <name> <owner/repo> …` (run in `flakes/ai`; `orca`
  and `superset` use it, Superset's pinned with `--pin cli-v<version>` to match
  the superset-cli package).
- `just update-skills` re-pulls every one, re-pinning a pinned skill to the
  newest stable release with the same tag prefix. `just skills` lists them with
  their origin. `just skill-changes` previews upstream diffs for both these and
  the `flake = false` skill inputs.

There is no manifest: `gh` records
`github-repo`/`github-path`/`github-ref`/`github-tree-sha` in each skill's own
**SKILL.md frontmatter**, which is what `update` and `list` read back.
Consequences:

- A skill written here by hand has no such metadata, so `update` warns and skips
  it (harmless). Don't hand-edit a vendored `SKILL.md`, the next update
  overwrites it; patch it via `patchSkill` instead.
- There is no `gh skill uninstall`, so retiring a collection is `rm -rf` on the
  directories `just skills` attributes to it.
- **`git add` the result before evaluating.** Untracked skills are invisible to
  `nix eval` and to a rebuild, and the failure looks like the skill silently not
  existing. The recipes `git add` for you.

## Skill values are pathlike or string

`modules.programs.ai.skills` values reach home-manager's `claude-code` module,
whose `mkSkillEntry` branches on
`lib.hm.strings.isPathLike content && lib.pathIsDirectory content` to decide
*symlink this directory to `skills/<name>/`* vs *write this value as
`skills/<name>/SKILL.md`*. `isPathLike` accepts a path, a store-path **string**,
or a derivation. A directory path is what you want for a multi-file skill; a
plain string gives you a single `SKILL.md`. The subflake then wraps every file or
string skill into a one-file store directory (`builders/skillDir.nix`): never
hand opencode or claude-code a bare store file, or opencode v2 recursively
watches all of `/nix/store` (ENOSPC).

## Patching an upstream skill

`patchSkill src subs` `readFile`s the upstream `SKILL.md` and `replaceStrings`
anchored spans, so a bump of the input keeps flowing in. The layers and the rules
are in `flakes/ai/AGENTS.md`; the patch goes in
`flakes/ai/content/skill-patches/<name>.nix`. Three things to know:

- The result is a **string**, so only single-file skills work this way (it drops
  any sibling files).
- It **asserts** every `from` anchor is still present, because `replaceStrings`
  otherwise no-ops silently and hands back vanilla upstream with no signal.
  Anchor on spans that survive rewording.
- The same value is forwarded to opencode/antigravity/copilot too, so phrase
  harness-specific edits conditionally rather than naming one harness's tool
  imperatively.

## `modules.programs.ai` never touches Claude Code's `.claude.json`

`configDir` is `$XDG_CONFIG_HOME/claude`, so the file is
`~/.config/claude/.claude.json`.

MCP servers reach Claude Code as a plugin home-manager generates: a `.mcp.json`
in `~/.config/claude/skills/claude-code-home-manager`, whose manifest name is
`hm`, hence the `mcp__plugin_hm_*` tool prefix. (A Claude Code older than 2.1.157
gets it through `--plugin-dir` on the wrapped binary instead.) Anything still
listed under `mcpServers` in `.claude.json` was added by
`claude mcp add -s user` and shadows the Nix-provided copy; drop it with
`claude mcp remove <name> -s user`.

## `settings.json` has several writers

It is only written when `programs.claude-code.settings != {}`. Owned by
`flakes/ai/hmModules/claude-code` (global prefs, marketplaces, enabled plugins,
`CLAUDE_CODE_PLUGIN_DIRS` via `pluginDirs`, and the Claude Code mods in
`flakes/ai/content/claude-mods`, enabled per preset with
`modules.programs.claude-code.mods.<name>.enable`), plus a hook block from every
module that wants one: `modules.programs.ai`'s `integrations/superset.nix` and
`modules.programs.herdr.enableClaudeIntegration`. Hook lists for the same event
concatenate, so modules never need to know about each other.

It is a real, writable file merged at activation, not a store symlink:
`modules.programs.claude-code.defaults` (effort, model, theme, …) survive runtime
edits like `/effort`, while `programs.claude-code.settings` is re-imposed on
every activation, so an installer's edit to a key Nix sets (`hooks.<event>`,
`env`) is overwritten. Put a preference the TUI changes in `defaults`, anything
that must hold in `settings`. See
`flakes/ai/docs/context/hmModules/claude-code.md`.

**When an upstream tool ships its hooks as a Claude plugin, enable the plugin
instead of declaring the hook block.** `modules.programs.claude-code`'s
`marketplaces` + `plugins` get the hooks *and* that repo's skills for two lines,
and don't depend on the tool's own installer. `mempalace@mempalace` is the worked
example.

## MCP: what a stdio backend's environment holds

mcp-gateway spawns stdio backends with only `HOME`, `PATH`, `PWD`, `SHLVL` and
`TMPDIR` plus the backend's own `env:` block; there is no inherit/passthrough
switch. For servers declared in `mcps`, the ai module's `toBackend` puts the
user's real `HOME` and `XDG_RUNTIME_DIR` in that block, so an agenix path
(`${XDG_RUNTIME_DIR}/agenix/<name>`) resolves. Anything else a server needs
(`WAYLAND_DISPLAY`, …) has to be in its own `env`. A backend added past `mcps`,
through `integrations.gateway.settings`, gets neither, and its wrapper must
re-derive the variable (`${XDG_RUNTIME_DIR:-/run/user/$(id -u)}`) or the path
collapses to `/agenix/<name>`.

In a wrapper that reads a secret, assign first, then export: `export VAR="$(cat
…)"` returns *export's* exit status, not the substitution's, so a failed read
sails past `set -e` and the server starts on an **empty credential**. This is
exactly how prod-db broke, back when `XDG_RUNTIME_DIR` was not forwarded: it died
on `Access denied … (using password: NO)` while grafana silently served an empty
token and still listed its 65 tools.

## MCP: a remote (HTTP) backend takes its credential from a header

`gateway.yaml` is generated into `/nix/store`, so a literal token in
`mcps.<name>.headers` is world-readable. Instead write
`headers."X-Foo" = "\${VAR}"` (mcp-gateway expands `${VAR}`/`${VAR:-default}`
in `headers` and `env`, nothing else; `http_url` is *not* expanded) and put
`VAR=…` in an agenix **dotenv** secret fed to the unit:

```nix
systemd.user.services.mcp-gateway.Service.EnvironmentFile = ["%t/agenix/<name>"];
```

It is a list, so presets' files concatenate. That is how `bifrost_work` and
`bifrost_personal` get their `Authorization`.

**Not `integrations.gateway.settings.env_files`**: the gateway can't expand the
agenix path and skips the file in silence
([presets/personal.md](../presets/personal.md) has the mechanism). The variable
is then the **empty string**, and the backend still starts and still lists its
tools, because `initialize` and `tools/list` are usually ungated; only
`tools/call` comes back 401.

## MCP: servers with an account live in Bifrost, not in `mcps`

The `gateway` LXC (private repo `viicslen-nix/gateway`) holds each upstream's
sign-in once per account. Hosts reach it through one backend per account:
`bifrost_work` (the `work` preset) and `bifrost_personal` (`personal`), each
sending its own Bifrost virtual key. Add such a server in Bifrost and allow it on
the keys; adding it to `mcps` brings back per-host sign-ins.

- Leave each Bifrost MCP client's **Code Mode off**: with it on, Bifrost lists
  only its four code-mode meta tools, so the local gateway's search, the only one
  agents use, never finds the upstream's tools. The setting lives in Bifrost's
  database, not in Nix.
- The two presets set `aiProfile.remoteMcps.enable = false`, because Bifrost also
  serves context7, gh_grep and linear.
- A server whose OAuth rejects Bifrost's redirect domain (Laravel Cloud) still
  goes in Bifrost, signed in through a localhost redirect (the gateway repo's
  README).

## MCP: debugging a dead gateway backend

Backend stderr is *not* journaled, and the gateway only reports
`Backend timeout: Request timed out`, so the real error is invisible. Don't
reproduce by running the wrapper from your shell or from
`/proc/<gateway-pid>/environ`: both have the full environment the backend never
gets, so a broken wrapper passes. Instead run a throwaway gateway on a spare port
with a config naming just that backend, its command wrapped in a script that
`exec`s the real one with `2>` redirected to a file.

## opencode has two majors, side by side

`modules.programs.opencode` is opencode **2.x**; v1 is
`modules.programs.opencode1`. `base` imports both. The launchers, paths, module namespaces and
`modules.programs.opencode.default` are in `flakes/ai/docs/context/README.md`
("`opencode` means v2 now"). What it leaves out:

- v2 renamed the config keys (`plugin`→`plugins`, `agent`→`agents`, an agent's
  `prompt`→`system`), so each major keeps its own module.
- Both write their config per file, never the directory, because opencode owns
  `service.json` in the same directory.
