{
  lib,
  pkgs,
  config,
  osConfig,
  homeModules,
  ...
}: let
  # A window rule cannot drop a window into an existing column — hence this script.
  loginLayout = pkgs.writeShellScript "niri-login-layout" ''
    set -u
    PATH=${lib.makeBinPath [pkgs.jq pkgs.coreutils]}:$PATH

    # ponytail: polls instead of reading niri's event stream. Login is the only
    # caller and no ghostty is running yet, so the first match is our window.
    await() {
      for _ in $(seq 100); do
        id=$(niri msg --json windows |
          jq -r --arg a "$1" 'map(select(.app_id == $a)) | .[0].id // empty')
        [ -n "$id" ] && { echo "$id"; return 0; }
        sleep 0.2
      done
      return 1
    }

    # Chromium/Electron fall back to their own popup windows for the whole session if no notification daemon is up yet.
    for _ in $(seq 100); do
      ${pkgs.systemd}/bin/busctl --user status org.freedesktop.Notifications >/dev/null 2>&1 && break
      sleep 0.2
    done

    vivaldi &
    legcord &
    await legcord >/dev/null || exit 0

    ghostty &
    gid=$(await com.mitchellh.ghostty) || exit 0
    niri msg action move-window-to-workspace --window-id "$gid" --focus false Communication
    niri msg action consume-or-expel-window-left --id "$gid"
    niri msg action set-window-height --id "$gid" 50%
  '';
in {
  imports = with homeModules; [
    programs.zen-browser
    programs.webapps
    programs.thunderbird
  ];

  home.packages = with pkgs; [
    google-chrome
    brave
    inputs.packages.flectar-mail.app-image
  ];

  modules.functionality.defaults.mailClient = config.modules.programs.thunderbird.finalPackage;

  modules.programs.t3code.serve = {
    tailscaleServe = true;
    # Not 443: tailscaled would take it from Traefik for every Tailnet client.
    tailscaleServePort = 8443;
  };

  programs = {
    niri.settings = lib.mkIf osConfig.programs.niri.enable {
      # Keys set the order: niri-flake creates workspaces sorted by key.
      workspaces = {
        "1-browser" = {
          name = "Browser";
          open-on-output = "DP-1";
        };
        "2-code" = {
          name = "Code";
          open-on-output = "DP-1";
        };
        "3-tools" = {
          name = "Tools";
          open-on-output = "DP-1";
        };
        "1-communication" = {
          name = "Communication";
          open-on-output = "DP-2";
        };
        "2-system" = {
          name = "System";
          open-on-output = "DP-2";
        };
        "3-notes" = {
          name = "Notes";
          open-on-output = "DP-2";
        };
        # Must stay "scratchpad": DMS finds its niri pad by this name.
        "4-scratchpad" = {
          name = "scratchpad";
          open-on-output = "DP-2";
        };
      };

      window-rules = [
        {
          matches = [{app-id = "^vivaldi";}];
          open-on-workspace = "Browser";
        }
        {
          matches = [{app-id = "^legcord$";}];
          open-on-workspace = "Communication";
        }
        {
          # Pinned only — nothing launches these at login.
          matches = [
            {app-id = "^jetbrains-phpstorm$";}
            {app-id = "^com\\.t3tools\\.T3Code";}
            {app-id = "^org\\.wails\\.gitura$";}
            {app-id = "(?i)^superset$";}
          ];
          open-on-workspace = "Code";
        }
        {
          matches = [{app-id = "^chatgpt$";}];
          open-on-output = "DP-2";
          default-floating-position = {
            x = 0;
            y = 0;
            relative-to = "bottom-left";
          };
        }
      ];

      spawn-at-startup = [{sh = "${loginLayout}";}];

      binds = {
        "Mod+F1".action.spawn = ["zen-browser"];
        "Mod+F2".action.spawn = ["phpstorm"];
        "Mod+F3".action.spawn = ["legcode" "--split=top" "kitty" "--split=bottom"];
        "Mod+F4".action.spawn = ["code" "--split=top" "kitty" "--split=bottom"];
      };
    };

    dank-material-shell.niri.includes.filesToInclude = [
      "custom"
    ];

    opencode2.settings.provider.ollama = {
      name = "Ollama";
      npm = "@ai-sdk/openai-compatible";
      models."qwen3.5".name = "Qwen 3.5";
      options.baseUrl = "http://localhost:11434/v1";
    };
  };

  services = {
    tailscale-systray = {
      enable = true;
      theme = "dark:nobg";
    };
    trayscale.enable = true;
  };
}
