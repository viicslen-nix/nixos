{
  flake.modules.homeManager.herdr = {
    lib,
    config,
    ...
  }: let
    cfg = config.modules.programs.herdr;
  in {
    options.modules.programs.herdr = {
      enable = lib.mkEnabledOption "Herdr";
      enableClaudeIntegration =
        lib.mkEnableOption "reporting Claude Code session state to Herdr"
        // {default = true;};
    };

    # `herdr integration install` puts the script there by hand, so a host may not have it.
    config.programs.claude-code.settings = lib.mkIf (cfg.enable && cfg.enableClaudeIntegration) {
      hooks.SessionStart = [
        {
          matcher = "*";
          hooks = [
            {
              type = "command";
              command = "f='${config.programs.claude-code.configDir}/hooks/herdr-agent-state.sh'; [ ! -e \"$f\" ] || bash \"$f\" session";
              timeout = 10;
            }
          ];
        }
      ];
    };

    config.programs.herdr = lib.mkIf cfg.enable {
      enable = true;
      settings = {
        onboarding = false;
        keys = {
          prefix = "ctrl+space";
          workspace_picker = "prefix+w";
          detach = "prefix+d";
          reload_config = "prefix+r";
          open_notification_target = "prefix+shift+o";
          previous_workspace = "prefix+(";
          next_workspace = "prefix+)";
          rename_tab = "prefix+comma";
          previous_tab = [
            "prefix+p"
            "prefix+ctrl+p"
            "prefix+ctrl+h"
          ];
          next_tab = [
            "prefix+n"
            "prefix+ctrl+n"
            "prefix+ctrl+l"
          ];
          close_tab = "prefix+&";
          last_pane = "prefix+semicolon";
          cycle_pane_next = "prefix+o";
          split_vertical = "prefix+|";
          resize_mode = "prefix+shift+r";
        };
      };
    };
  };
}
