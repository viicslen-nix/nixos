# use zshell for shell commands
set shell := ["zsh", "-c"]

############################################################################
#
#  Development Commands
#
############################################################################

# Open a nix shell with the flake
repl *ARGS:
  nixos-rebuild repl --flake . {{ARGS}}

# Check the syntax of a nix file
check-file FILE *ARGS:
  nix-instantiate --parse-only {{FILE}} {{ARGS}}

# Run the format and lint checks CI runs, without editing (`just fmt` fixes what it can)
lint:
  #!/usr/bin/env bash
  set -euo pipefail
  git ls-files --others --exclude-standard | sed 's/^/not checked until `git add`: /' >&2
  cap=(systemd-run --user --scope -q -p MemoryMax=8G -p MemorySwapMax=0)
  "${cap[@]}" true 2>/dev/null || cap=(env GC_MAXIMUM_HEAP_SIZE=8G)
  "${cap[@]}" nix build --no-link -L .#checks.x86_64-linux.treefmt .#checks.x86_64-linux.pre-commit

# Format the nix files in this repo
fmt PATH='.' *ARGS:
  nix fmt {{PATH}} {{ARGS}}

# List what a host installs and enables (packages, modules, programs, services,
# containers, units), each with the preset/host/module file that put it there
# Usage: just inventory [HOST | --all] [--markdown] [--save] [--json] [--dupes]
inventory *ARGS:
  @bash parts/inventory/inventory.sh {{ARGS}}

############################################################################
#
#  Build Commands
#
############################################################################

# Build a specific host configuration
# Usage: just build home-desktop
build HOST *ARGS:
  nix build .#nixosConfigurations.{{HOST}}.config.system.build.toplevel --print-build-logs {{ARGS}}

# Runs parts/checks.nix, which skips the hosts known not to evaluate.
# Heavy — see the resource-safety notes in AGENTS.md before running.
# Build every host configuration
build-all *ARGS:
  nix flake check --print-build-logs {{ARGS}}

############################################################################
#
#  Update Commands
#
############################################################################

# Update everything hosts build: subflake locks, vendored skills, outdated
# local packages, then every root input (last, so it copies all of the above)
update:
  for d in flakes/*/; do {{just_executable()}} lock-subflake "$d"; done
  cd flakes/ai && just update-skills
  cd flakes/packages && just bump-outdated
  nix flake update

# Update root flake inputs only
update-main *ARGS:
  nix flake update {{ARGS}}

# Update specific flake input
# Usage: just update-input nixpkgs
update-input INPUT *ARGS:
  nix flake update {{INPUT}} {{ARGS}}

# Search the omniflake index for a flake, at the rev this flake pins. Prints
# the attribute names — what goes on the right of the `omniInputs` mapping in
# flake.nix. No TERM lists all ~12k. Forces no fetch: it only reads index.json.
# Usage: just omniflake-search sops
omniflake-search *TERM:
  @rev=$(jq -r '.nodes.omniflake.locked.rev' flake.lock); \
  nix eval --json "github:fzakaria/omniflake/$rev#lib.names" \
    | jq -r '.[]' \
    | grep -i -- "{{TERM}}" \
    || echo "no flake matching '{{TERM}}' in the index"

# Update flake lock file of a specific subflake and refresh the root flake input
# Usage: just update-subflake nixvim
update-subflake NAME *ARGS: (lock-subflake "flakes/" + NAME)
  nix flake update "{{NAME}}" {{ARGS}}

# Commit the lock too: the root's re-lock may copy the committed one, not the working tree's
[private]
lock-subflake DIR:
  nix flake update --flake "path:{{DIR}}"
  git -C "{{DIR}}" diff --quiet -- flake.lock || git -C "{{DIR}}" commit -q -m "chore: update flake inputs" -- flake.lock

AI_PACKAGES := "ccstatusline coderabbit open-code-review github.copilot-cli github.copilot-desktop nvim.mcp-hub openwiki openwork pi-roam python.browser-harness python.cdp-use python.fetch-use python.jev-ultrafast python.mempalace superset.cli superset.desktop t3code.app-image t3code.nightly"

# Update the AI stack: the ai subflake's inputs (opencode, pi, skill repos),
# its vendored skills, the AI packages in flakes/packages, and the root
# llm-agents + ai + gitura pins hosts actually build
update-ai: (lock-subflake "flakes/ai")
  cd flakes/ai && just update-skills
  cd flakes/packages && just bump-outdated {{AI_PACKAGES}}
  nix flake update ai llm-agents gitura

# Vendor an upstream AI skill collection into the ai subflake, for repos too
# large to carry as a flake input. Commit the result inside flakes/ai.
# Usage: just vendor-skills plannotator/effective-html --all
#        just vendor-skills plannotator/effective-html html-plan
vendor-skills REPO *ARGS:
  cd flakes/ai && just vendor-skills {{REPO}} {{ARGS}}

# Pull upstream changes into every vendored skill
# Usage: just update-skills [--dry-run]
update-skills *ARGS:
  cd flakes/ai && just update-skills {{ARGS}}

# Show upstream changes to skill inputs and vendored skills since our pins
skill-changes:
  @cd flakes/ai && just skill-changes

# Regenerate flake.nix's nixConfig block from caches.nix. Needed because nix
# rejects a computed flake config value — the list and its strings must both be
# syntactic — so this is the one place the table cannot simply be imported.
sync-caches:
  #!/usr/bin/env bash
  set -euo pipefail
  block=$(nix eval --impure --raw --expr \
    'let lib = (builtins.getFlake "nixpkgs").lib;
     in (import ./caches.nix { inherit lib; checkDrift = false; }).nixConfigBlock')
  awk -v block="$block" '
    /# BEGIN generated from caches.nix/ { print; printf "%s\n", block; skip = 1; next }
    /# END generated/                   { skip = 0 }
    !skip                               { print }
  ' flake.nix > flake.nix.new
  mv flake.nix.new flake.nix
  echo "flake.nix nixConfig regenerated from caches.nix"

# List the vendored skills with the repo and ref each came from
skills:
  @cd flakes/ai && just skills

# List the local package attrs in flakes/packages (as `just bump` takes them)
packages:
  @cd flakes/packages && just packages

# Compare each local package against the latest version upstream (GitHub
# releases, npm, PyPI, or the vendor's own endpoint)
# Read-only: no file edits — feed the results to `just bump <attr>`
outdated:
  @cd flakes/packages && just outdated

# Bump version + hash of a local package in flakes/packages
# Attr = its path under by-name/, e.g. t3code.nightly, superset.cli, coderabbit
# Usage: just bump coderabbit --version 0.4.5   (or --version skip for hash only)
bump ATTR *ARGS:
  @cd flakes/packages && just bump {{ATTR}} {{ARGS}}

# Bump every package `just outdated` reports as behind, to that exact version
# Usage: just bump-outdated [ATTR...] [--commit]
bump-outdated *ARGS:
  @cd flakes/packages && just bump-outdated {{ARGS}}

# Try to bump every local package; prints the ones nix-update can't resolve
bump-all *ARGS:
  @cd flakes/packages && just bump-all {{ARGS}}

# Full system update (flake + rebuild)
full-upgrade *ARGS:
  just update
  just upgrade boot {{ARGS}}

############################################################################
#
#  Deployment Commands
#
############################################################################

# Rebuild and switch to new configuration
# Usage: just rebuild [switch|boot|test]
rebuild COMMAND='switch' *ARGS:
  sudo nixos-rebuild {{COMMAND}} --flake . {{ARGS}}

# Rebuild using path: prefix (for dirty trees)
rebuild-path COMMAND='switch' *ARGS:
  sudo nixos-rebuild {{COMMAND}} --flake path:. {{ARGS}}

# Rebuild using nh helper utility
upgrade COMMAND='switch' *ARGS:
  nh os {{COMMAND}} --ask "path:." {{ARGS}} --accept-flake-config

# Build HOST's config here and activate it over SSH
# Usage: just deploy agents [switch|boot|test]
deploy HOST COMMAND='switch' *ARGS:
  nh os {{COMMAND}} --ask "path:." -H {{HOST}} --target-host {{HOST}} {{ARGS}} --accept-flake-config

DEPLOY_HOSTS := "agents home-desktop dostov-dev"

# Build every host in one nh build, then activate each with nh (diff + ask):
# this machine locally, the rest over SSH. A build failure deploys nothing; a
# failed activation is reported at the end instead of stopping the rest
# Usage: just deploy-all [switch|boot|test|build] [HOST...]
deploy-all COMMAND='switch' *HOSTS:
  #!/usr/bin/env bash
  set -uo pipefail
  case {{COMMAND}} in switch|boot|test|build) ;; *) echo "Command first: just deploy-all [switch|boot|test|build] [HOST...]" >&2; exit 2 ;; esac
  hosts=({{ if HOSTS == "" { DEPLOY_HOSTS } else { HOSTS } }})
  out=$(mktemp -d)
  trap 'rm -rf "$out"' EXIT
  attrs=(); for h in "${hosts[@]:1}"; do attrs+=("path:.#nixosConfigurations.$h.config.system.build.toplevel"); done
  nh os build "path:." -H "${hosts[0]}" --diff never --out-link "$out/sys" --accept-flake-config -- "${attrs[@]}" || exit 1
  self=$(hostname)
  failed=()
  for i in "${!hosts[@]}"; do
    h=${hosts[$i]}
    # nix names the links sys, sys-1, sys-2, … in installable order
    link="$out/sys"; [ "$i" -gt 0 ] && link+="-$i"
    echo "==> $h"
    target=(); [ "$h" != "$self" ] && target=(--target-host "$h")
    nh os {{COMMAND}} --ask "$link" "${target[@]}" || failed+=("$h")
  done
  if [ ${#failed[@]} -gt 0 ]; then
    echo "Failed: ${failed[*]}" >&2
    exit 1
  fi

# Commit changes and upgrade system
commit-and-upgrade MESSAGE COMMAND='switch' *ARGS:
  git add .
  git commit -m "{{MESSAGE}}"
  nh os {{COMMAND}} {{ARGS}}

############################################################################
#
#  Secrets Commands
#
############################################################################

# Edit or create an agenix secret in $EDITOR, or pipe the new value in.
# NAME is the path under secrets/, with or without `secrets/` and `.age`.
# Usage: just secret cliproxyapi/api-key
#        printf %s "$TOKEN" | just secret github/nix-token
secret NAME:
  #!/usr/bin/env bash
  set -euo pipefail
  name={{quote(NAME)}}
  name=${name#secrets/}
  name=${name%.age}
  file="$name.age"
  if ! grep -qF "\"$file\"" secrets/default.nix; then
    echo "error: no rule for $file; add \"$file\".publicKeys = [ageKey]; to secrets/default.nix first" >&2
    exit 1
  fi
  # agenix resolves rule paths against the rules file's directory.
  cd secrets && AGENIX_RULES=default.nix nix run agenix -- -e "$file" -i "$HOME/.ssh/agenix-pq"

############################################################################
#
#  Server Commands
#
############################################################################

# Install the portable tmux config on a non-NixOS server; NAME labels it in the status bar
# Usage: just tmux-push inventory@webapps webapps
tmux-push HOST NAME='':
  ssh {{HOST}} 'set -e; dir="$HOME/.config/tmux"; mkdir -p "$dir"; \
    if [ -f ~/.tmux.conf ]; then mv ~/.tmux.conf "$dir/tmux.conf.pre-push"; fi; \
    cat > "$dir/tmux.conf"; \
    if [ -n "{{NAME}}" ]; then echo "set -g @server_name {{NAME}}" > "$dir/local.conf"; fi; \
    tmux source-file "$dir/tmux.conf" 2>/dev/null || true' < flakes/home/modules/tmux/server.conf

# (Re-)register one of this host's actions-runner containers: drops its saved
# registration, writes a fresh token and restarts it. Run within the hour.
# Usage: just register-runner [RUNNER] [ORG]  (RUNNER is 1..count, or OWNER/REPO for one of `repos` or `engineRepos`)
register-runner RUNNER='1' ORG='FmTod':
  #!/usr/bin/env bash
  set -euo pipefail
  runner="{{RUNNER}}" scope="orgs/{{ORG}}"
  if [[ "$runner" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]]; then
    scope="repos/$runner"
  elif [[ ! "$runner" =~ ^[1-9][0-9]*$ ]]; then
    echo "RUNNER must be a number or OWNER/REPO, got '$runner'" >&2; exit 1
  fi
  name=actions-runner; [ "$runner" = 1 ] || name="actions-runner-${runner//\//-}"
  dir=/var/lib/$name
  token=$(gh api -X POST "$scope/actions/runners/registration-token" -q .token)
  sudo install -d -m 700 "$dir" "$dir/config"
  sudo find "$dir/config" -mindepth 1 -delete
  printf 'RUNNER_TOKEN=%s\n' "$token" | sudo install -m 600 /dev/stdin "$dir/token.env"
  for unit in "podman-$name" "docker-$name"; do
    if systemctl cat "$unit.service" &>/dev/null; then
      sudo systemctl restart "$unit.service"
      echo "registered via $unit; check: gh api $scope/actions/runners -q '.runners[].name'"
      exit 0
    fi
  done
  echo "token written; the runner registers on the next rebuild (token expires in 1h)"

############################################################################
#
#  Maintenance Commands
#
############################################################################

# Remove all generations older than 7 days
clean *ARGS:
  nh clean all -K 7d {{ARGS}}
  sudo nix profile wipe-history --profile /nix/var/nix/profiles/system  --older-than 7d

# Garbage collect all unused nix store entries
gc *ARGS:
  sudo nix store gc --debug
  sudo nix-collect-garbage --delete-old {{ARGS}}

# Optimize nix store (deduplicate)
optimize *ARGS:
  nix-store --optimise {{ARGS}}

# List all generations of the system profile
history *ARGS:
  nix profile history --profile /nix/var/nix/profiles/system {{ARGS}}

############################################################################
#
#  Git Commands
#
############################################################################

# Commit pending changes
commit MESSAGE *ARGS:
  git add .
  git commit -m "{{MESSAGE}}" {{ARGS}}

# Pull the repo, then every submodule's main (git alias `su`)
pull:
  git pull
  git submodule foreach 'git checkout main && git pull'

# Commit and push changes
push MESSAGE *ARGS:
  git add .
  git commit -m "{{MESSAGE}}"
  git push {{ARGS}}
