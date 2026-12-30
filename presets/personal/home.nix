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

  # Hermes keeps its state in ~/.hermes unless HERMES_HOME says otherwise.
  hermes-desktop = pkgs.symlinkJoin {
    name = "hermes-desktop-${pkgs.inputs.llm-agents.hermes-desktop.version}";
    paths = [pkgs.inputs.llm-agents.hermes-desktop];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/hermes-desktop \
        --run 'export HERMES_HOME="''${HERMES_HOME:-''${XDG_DATA_HOME:-$HOME/.local/share}/hermes}"'
    '';
  };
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
      hermes-desktop
      (mkWebApp {
        name = "gemini";
        url = "https://gemini.google.com/agent";
        desktopName = "Gemini";
        icon = fetchurl {
          url = "https://upload.wikimedia.org/wikipedia/commons/1/1d/Google_Gemini_icon_2025.svg";
          hash = "sha256-zaLfZjHV+iJ94/oE7XjPNU+RC6kqnwhudFVlXBCtnQk=";
        };
      })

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
    pi.roam.enable = true;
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
      {
        matches = [{app-id = "^webapp-gemini$";}];
        open-floating = true;
        default-column-width.proportion = 0.5;
      }
    ];
  };
}
