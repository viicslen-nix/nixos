{
  flake.modules.homeManager.worktrunk = {
    lib,
    pkgs,
    config,
    inputs,
    ...
  }:
    with lib; let
      name = "worktrunk";
      namespace = "programs";

      cfg = config.modules.${namespace}.${name};

      tomlFormat = pkgs.formats.toml {};

      commitScript = pkgs.writeShellScript "worktrunk-commit" ''
        f=$(mktemp)
        printf '\n\n' > "$f"
        sed 's/^/# /' >> "$f"
        ''${EDITOR:-vi} "$f" < /dev/tty > /dev/tty
        grep -v '^#' "$f"
      '';

      # `=name` is an exact tmux target; a bare name prefix-matches `repo@feat` to `repo@feat-x`.
      postSwitchScript = pkgs.writeShellScript "worktrunk-post-switch" ''
        S=$1
        W=$2

        tmux has-session -t "=$S" 2>/dev/null || tmux new-session -d -s "$S" -c "$W"

        if [ -n "''${TMUX:-}" ]; then
          tmux switch-client -t "=$S"
        else
          tmux attach-session -t "=$S"
        fi
      '';

      # Never kill the session `wt` itself runs in — that takes the removal down mid-hook.
      killSessionScript = pkgs.writeShellScript "worktrunk-kill-session" ''
        [ "$(tmux display -p '#S' 2>/dev/null)" = "$1" ] || tmux kill-session -t "=$1" 2>/dev/null || true
      '';

      dashboard = pkgs.writeShellApplication {
        name = "wt-dashboard";
        runtimeInputs = with pkgs; [config.programs.worktrunk.package fzf jq git tmux coreutils gnugrep xdg-utils];
        text = builtins.readFile ./dashboard.sh;
      };
    in {
      options.modules.${namespace}.${name} = {
        enable = mkEnabledOption (mdDoc name);

        tmux = {
          enable = mkEnableOption (mdDoc "tmux session per worktree");
        };

        review = {
          enable = mkEnableOption (mdDoc "`wt review` alias that opens the worktree in gitura");
        };

        settings = mkOption {
          inherit (tomlFormat) type;
          default = {
            merge.squash = false;
            commit.generation.command = "${commitScript}";
            worktree-path = "~/Projects/.worktrees/{{ repo }}/{{ branch | sanitize }}";
            list = {
              summary = false;
              json-schema = 2;
            };
            aliases = {
              create = "wt switch --no-cd --create {{ args }}";
              delete = "wt remove --force -D  {{ args }}";
              workspace = "wt switch --base=@ --create  {{ args }}";
              since-main = "git log --oneline {{ default_branch }}..HEAD";
              # RAYON_NUM_THREADS caps both the integration scan and the removal workers.
              prune-stale = "RAYON_NUM_THREADS=4 wt step prune --min-age=2h {{ args }}";
              prune = ''
                wt prune-stale {{ args }}
                case " {{ args }} " in
                  *" --dry-run "*) wt prune-merged ;;
                  *) wt prune-merged --apply ;;
                esac
              '';
              prune-merged = ''
                prs=$(gh pr list --state merged --limit 1000 --json headRefName,headRefOid) || exit 1
                open=$(gh pr list --state open --limit 1000 --json headRefName --jq '.[].headRefName') || exit 1
                rows=$(wt list --format=json | jq -r --argjson prs "$prs" --arg open "$open" '
                  ($open | split("\n")) as $o
                  | .items[] | select(.worktree != null and (.worktree.main | not) and .branch != null)
                  | .branch as $b | select($b | IN($o[]) | not)
                  | [$prs[] | select(.headRefName == $b) | .headRefOid] as $oids | select($oids != [])
                  | [$b, .worktree.path, ($oids | join(" "))] | @tsv') || exit 1
                targets=""
                tab=$(printf '\t')
                while IFS="$tab" read -r branch path oids; do
                  [ -n "$branch" ] || continue
                  shipped=""
                  for oid in $oids; do
                    git -C "$path" merge-base --is-ancestor HEAD "$oid" 2>/dev/null && shipped=1
                  done
                  if [ -z "$shipped" ]; then
                    echo "skip $branch: has commits its merged PR doesn't"
                  elif [ -n "$(git -C "$path" status --porcelain --ignore-submodules=all)" ]; then
                    echo "skip $branch: has local changes"
                  else
                    targets="$targets $branch"
                  fi
                done <<EOF
                $rows
                EOF
                [ -n "$targets" ] || { echo "No clean worktrees with a merged PR"; exit 0; }
                echo "Merged PR:$targets"
                case " {{ args }} " in
                  *" --apply "*) wt remove -f $targets ;;
                  *) echo "Dry run; remove them with: wt prune-merged --apply" ;;
                esac
              '';
              mv = ''
                if git diff --quiet HEAD && test -z "$(git ls-files --others --exclude-standard)"; then
                  wt switch --create {{ to }} --execute="{{ args }}"
                else
                  git stash push --include-untracked --quiet
                  wt switch --create {{ to }} --execute="git stash pop --index; {{ args }}"
                fi
              '';
              cp = ''
                if git diff --quiet HEAD && test -z "$(git ls-files --others --exclude-standard)"; then
                  wt switch --create {{ to }} --execute="{{ args }}"
                else
                  git stash push --include-untracked --quiet
                  git stash apply --index --quiet
                  wt switch --create {{ to }} --execute="git stash pop --index; {{ args }}"
                fi
              '';
            };
            projects."github.com/FmTod/mylisterhub-main-app" = {
              pre-start.dirnev = "direnv allow";
            };
          };
          description = ''
            Configuration written to {file}`$XDG_CONFIG_HOME/worktrunk/config.toml`.
            See <https://github.com/max-sixty/worktrunk> for the available options.
          '';
          example = literalExpression ''
            {
              worktree-path = "../{{ repo }}@{{ branch | sanitize }}";
              commit.generation.command = "llm -m claude-haiku-4.5";
            }
          '';
        };
      };

      config = mkIf cfg.enable {
        programs.worktrunk = {
          enable = true;
          package = inputs.worktrunk.packages.${pkgs.stdenv.hostPlatform.system}.worktrunk;
          enableBashIntegration = true;
          enableZshIntegration = true;
          enableFishIntegration = true;
          enableNushellIntegration = true;
        };

        xdg.configFile."worktrunk/config.toml" = let
          # The session template is repeated in `dashboard.sh`'s jq; change all three together.
          tmuxSettings = optionalAttrs cfg.tmux.enable {
            pre-remove.tmux = "${killSessionScript} '{{ repo }}@{{ branch | sanitize }}'";
            # `{% raw %}` survives the alias engine's pass so `wt switch` renders the inner template; each arg after `--` is one literal argv entry.
            aliases.tmux = "wt switch {{ args }} --no-cd --execute=${postSwitchScript} -- '{% raw %}{{ repo }}@{{ branch | sanitize }}{% endraw %}' '{% raw %}{{ worktree_path }}{% endraw %}'";
          };
          reviewSettings = optionalAttrs cfg.review.enable {
            # Detached so callers (T3 scripts, shells) aren't held open by the GUI.
            aliases.review = "setsid -f gitura --local {{ worktree_path }} >/dev/null 2>&1";
          };
          mergedSettings = foldl' recursiveUpdate cfg.settings [tmuxSettings reviewSettings];
        in
          mkIf (cfg.settings != {}) {
            source = tomlFormat.generate "worktrunk-config" mergedSettings;
          };

        home.packages = mkIf cfg.tmux.enable [dashboard];

        # By name, not store path: a long-lived tmux server keeps the old binding past a rebuild and GC.
        programs.tmux.extraConfig = mkIf cfg.tmux.enable (mkAfter ''
          bind-key W display-popup -E -d "#{pane_current_path}" -w 90% -h 85% -T " worktrees " wt-dashboard
        '');
      };
    };
}
