# CONTEXT

The `personal` preset. This file holds the reasoning behind `default.nix` and
`home.nix`.

## What lives here

Your own apps, as `home.packages` in `home.nix`: chat, media, notes and
drawing, the phone tools, and nixvim. Coding tools are in `dev`. `default.nix`
keeps only what needs the system: qmk, homarr, localsend, `adbusers`.

## Desktop gating

qmk, homarr and localsend all default to enabled by their modules, so
`default.nix` sets them to `modules.presets.desktop.enable` explicitly; the GUI
apps in `home.nix` sit in the gated list for the same reason. A headless host
with `personal` gets the CLI set only.

`adbusers` is granted here, not in `base`: android-tools is a personal package,
and a server has no reason to carry the group.

## AI config

What is left of the personal AI config after the portable half moved to the
`ai` subflake. The harnesses, the profile and the CLIProxyAPI proxy are the `ai`
preset's; `home.nix` imports only the `ai` module, for the options it sets, and
adds what cannot travel: the agenix-backed proxy key (overriding the preset's
plain-file default), the `bifrost_personal` MCP backend with its key, and the
browser-harness integration.

Skills, commands, prompts, plugins and the credential-free MCP backends live in
`flakes/ai/content` and `flakes/ai/hmModules/profile.nix`, and their story moved
with them.

`modules.programs.ai.skills` and `.mcps` merge across definitions, which is what
lets this preset and the `work` preset each add to what the profile sets rather
than replacing it.


### Why the key arrives as a systemd `EnvironmentFile`

`age.secrets.bifrost-personal-vk` is a dotenv file (`BIFROST_VK_PERSONAL=…`)
feeding the `${…}` in the `bifrost_personal` backend's header, so the key never
lands in the world-readable `gateway.yaml` in `/nix/store`.

It is fed to the unit as `systemd.user.services.mcp-gateway.Service.EnvironmentFile`,
**not** as the gateway's own `env_files`. home-manager's agenix reports `.path`
as the *literal* `${XDG_RUNTIME_DIR}/agenix/<name>` for a shell to expand, and
the gateway's loader expands only `~`. It would skip the unresolved path, leave
the variable unset, and — `expand_string` having no default — send an **empty**
header, which Bifrost answers with a 401. systemd expands `%t` to
`XDG_RUNTIME_DIR` itself, and (with no `-` prefix) refuses to start the unit if
the file is missing, so a failed read is loud instead of silent.

## Why `chatgpt` runs under its own `CODEX_HOME`

nixpkgs' `chatgpt` is the Codex desktop app, so it reads `$CODEX_HOME/config.toml`.
With the `ai` preset's `proxy.default`, that file sets `model_provider = "proxy"`,
so the app opened signed in to CLIProxyAPI. Logging out had no effect, because
the provider comes from the config, not from a login. The wrapper points the app
at `$XDG_CONFIG_HOME/codex-desktop` instead, which gives it a clean config and its own ChatGPT
login. The cost is that it doesn't see the Nix-managed MCP servers, hooks or skills.

## Why `hermes-desktop` is wrapped

It comes from `llm-agents`, because nixpkgs doesn't have it. Hermes keeps its
config, sessions and memory in `~/.hermes` unless `HERMES_HOME` is set, so the
wrapper defaults that to `$XDG_DATA_HOME/hermes`. The `hermes` CLI isn't
installed; if it is added later it needs the same `HERMES_HOME`, or it starts
with separate state.
