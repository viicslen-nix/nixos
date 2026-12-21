{
  lib,
  pkgs,
  config,
  inputs,
  osConfig,
  options,
  ...
}:
with lib; let
  desktop = osConfig.modules.presets.desktop.enable;

  # The Codex desktop app reads CODEX_HOME, whose Nix config pins the proxy provider.
  chatgpt = pkgs.symlinkJoin {
    name = "chatgpt-${pkgs.chatgpt.version}";
    paths = [pkgs.chatgpt];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/chatgpt \
        --run 'export CODEX_HOME="''${XDG_CONFIG_HOME:-$HOME/.config}/codex-desktop"' \
        --run 'mkdir -p "$CODEX_HOME"'
    '';
  };

  # `pi-roam` starts the server unless it runs and prints a fresh owner sign-in link; Linux has no desktop app yet.
  piRoamApp = pkgs.writeShellScriptBin "pi-roam-app" ''
    url=$(${getExe pkgs.local.pi-roam} 2>/dev/null | sed -n 's/.*Open \(http[^ ]*\).*/\1/p' | tail -n 1)
    exec ${getExe pkgs.chromium} --class=pi-roam --ozone-platform-hint=auto \
      --app="''${url:-http://127.0.0.1:8799/}" "$@"
  '';
in {
  imports = [inputs.ai.homeManagerModules.ai];

  home.packages = with pkgs;
    [
      # Editor
      pkgs.inputs.nixvim.default

      # Terminal
      yazi
      asciinema

      # Phone
      android-tools

      # AI
      local.pi-roam
    ]
    # GUI apps only on graphical hosts (excluded on WSL/headless).
    ++ lib.optionals desktop [
      # Phone
      scrcpy
      qtscrcpy

      # Chat
      legcord
      discord
      ferdium
      chatgpt
      piRoamApp

      # Media
      ytmdesktop
      kooha

      # Office & notes
      onlyoffice-desktopeditors
      obsidian
      drawing
      drawio

      # Browsers
      luakit

      # Keyboard
      vial
    ];

  age.secrets = {
    bifrost-personal-vk.file = ../../secrets/bifrost/personal-vk.age;
    cliproxyapi-api-key.file = ../../secrets/cliproxyapi/api-key.age;
  };

  # Not the gateway's `env_files` — it can't expand the path, sending an empty header.
  systemd.user.services.mcp-gateway.Service.EnvironmentFile = ["%t/agenix/bifrost-personal-vk"];

  modules.programs = {
    aiProfile.remoteMcps.enable = false;
    ai = {
      integrations = {
        browser-harness = {
          enable = true;
          headless.enable = true;
        };
        agent-desktop.enable = mkIf desktop true;
      };
      # The personal accounts of every server the gateway LXC holds; `work` adds its own key.
      mcps.bifrost_personal = {
        url = "https://gateway.tailb6b9b6.ts.net/mcp";
        headers.Authorization = "Bearer \${BIFROST_VK_PERSONAL}";
      };
      proxy.apiKeyFile = config.age.secrets.cliproxyapi-api-key.path;
    };
  };

  services.flameshot.enable = mkIf desktop true;

  xdg.desktopEntries.pi-roam = mkIf desktop {
    name = "Pi Roam";
    exec = "pi-roam-app";
    icon = "pi-roam";
    terminal = false;
    categories = ["Development"];
    settings.StartupWMClass = "pi-roam";
  };

  # optionalAttrs, not mkIf: the niri option path doesn't exist on hosts without niri (wsl).
  programs = optionalAttrs (options.programs ? niri) {
    # Blur is a DMS window rule (dms/windowrules.kdl): niri-flake has no background-effect option.
    niri.settings.window-rules = mkIf (desktop && osConfig.programs.niri.enable) [
      {
        matches = [{app-id = "^(chatgpt|com\\.github\\.dagmoller\\.whatsapp-electron)$";}];
        open-floating = true;
        default-column-width.fixed = 480;
        default-window-height.fixed = 791;
        opacity = 0.9;
      }
      {
        matches = [
          {
            app-id = "^(chatgpt|com\\.github\\.dagmoller\\.whatsapp-electron)$";
            is-floating = true;
          }
        ];
        opacity = 0.8;
      }
    ];
  };
}
