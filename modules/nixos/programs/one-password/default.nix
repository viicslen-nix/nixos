{
  flake.modules.nixos.one-password = {
    lib,
    pkgs,
    config,
    inputs,
    options,
    users,
    ...
  }:
    with lib;
    with inputs.self.lib; let
      name = "onePassword";
      namespace = "programs";

      cfg = config.modules.${namespace}.${name};

      homeManagerLoaded = builtins.hasAttr "home-manager" options;
    in {
      options.modules.${namespace}.${name} = {
        enable = mkEnabledOption "1Password";
        socket = mkOption {
          type = types.str;
          default = "~/.1password/agent.sock";
          description = "The path to the 1Password socket";
        };
        users = mkOption {
          type = types.listOf types.str;
          default = [];
          description = "The users to run 1Password as";
        };
        autostart = mkOption {
          type = types.bool;
          default = true;
          description = "Enable autostart for 1Password";
        };
        plugins = mkOption {
          type = types.listOf types.package;
          default = [];
          description = "The list of shell plugins to install";
        };
        allowedCustomBrowsers = mkOption {
          type = types.listOf types.str;
          default = [];
          description = "The list of browsers to allow 1Password to open";
        };
        nativeMessagingDirs = mkOption {
          type = types.listOf types.str;
          default = [];
          example = ["litura"];
          description = "Chromium user data directories, relative to `$XDG_DATA_HOME`, of browsers 1Password does not register itself with";
        };
      };

      config = mkIf cfg.enable (mkMerge [
        {
          # Enable the 1Password CLI
          programs._1password.enable = true;
          # programs._1password.package = pkgs.stable._1password;

          # Enable the 1Password GUI and configure the polkit policy
          programs._1password-gui = {
            enable = true;
            polkitPolicyOwners = cfg.users;
            # package = pkgs.stable._1password-gui;
          };

          # Configure the environment variable for the 1Password socket
          environment.sessionVariables = {
            SSH_AUTH_SOCK = cfg.socket;
          };

          environment.etc = {
            "1password/custom_allowed_browsers" = {
              # get the list from the cfg and join it with new lines
              text = ''
                ${concatStringsSep "\n" cfg.allowedCustomBrowsers}
              '';
              mode = "0755";
            };
          };
        }
        (mkIf homeManagerLoaded {
          home-manager.users = lib.genAttrs cfg.users (_user: {
            imports = [
              inputs.one-password-shell-plugins.hmModules.default
            ];

            # Configure the environment variable for the 1Password socket
            home.sessionVariables = {
              SSH_AUTH_SOCK = cfg.socket;

              # Skip the SSH agent workaround
              GSM_SKIP_SSH_AGENT_WORKAROUND = "1";
            };

            xdg = {
              enable = mkDefault true;
              dataFile = listToAttrs (map (dir:
                nameValuePair "${dir}/NativeMessagingHosts/com.1password.1password.json" {
                  text = builtins.toJSON {
                    name = "com.1password.1password";
                    description = "1Password BrowserSupport";
                    path = "${config.security.wrapperDir}/1Password-BrowserSupport";
                    type = "stdio";
                    allowed_origins = ["chrome-extension://aeblfdkhhhdcdjpifhhbdiojplfjncoa/"];
                  };
                })
              cfg.nativeMessagingDirs);
            };

            # A short delay lets the shell's tray come up before 1Password registers its icon.
            home.autostart = mkIf cfg.autostart [
              {
                package = pkgs._1password-gui;
                args = ["--silent"];
                delay = 5;
              }
            ];

            programs = {
              _1password-shell-plugins = {
                # enable 1Password shell plugins for bash, zsh, and fish shell
                enable = true;
                # the specified packages as well as 1Password CLI will be
                # automatically installed and configured to use shell plugins
                inherit (cfg) plugins;
              };

              # Configure the SSH client to use the 1Password socket
              ssh.settings."*".IdentityAgent = cfg.socket;
            };

            # Configure the 1Password quick access keybinding for gnome
            dconf.settings = {
              "org/gnome/settings-daemon/plugins/media-keys" = {
                custom-keybindings = ["/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/"];
              };

              "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0" = {
                binding = "<Shift><Control>space";
                command = "1password --quick-access";
                name = "1Password";
              };
            };
          });
        })
        (persistence.mkHmPersistence {
          inherit options;
          inherit (cfg) users;
          configDirs = ["1Password" "op"];
        })
      ]);
    };
}
