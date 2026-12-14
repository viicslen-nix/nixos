{
  flake.modules.nixos.theming = {
    lib,
    pkgs,
    inputs,
    config,
    options,
    ...
  }:
    with lib; let
      name = "theming";
      namespace = "core";

      cfg = config.modules.${namespace}.${name};

      homeManagerLoaded = builtins.hasAttr "home-manager" options;

      defaultWallpaper = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/JaKooLit/Wallpaper-Bank/c06358ea75720b6e9d3c779677c7dcf76576fb42/wallpapers/Lofi-Urban-Nightscape.png";
        sha256 = "sha256-YfHrEWLRomDRDbyboXNccMYKOuMY1JjHVczp3qb8U1c=";
      };
      plymouthLogo = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/NixOS/nixos-artwork/f84c13adae08e860a7c3f76ab3a9bef916d276cc/logo/nix-snowflake-colours.svg";
        sha256 = "pHYa+d5f6MAaY8xWd3lDjhagS+nvwDL3w7zSsQyqH7A=";
      };

      # Disable every requested stylix target that actually exists in the option
      # tree — naming one stylix doesn't know about would be an eval error.
      createDisabledTargets = targetsList: stylixOptions: let
        exists = target: hasAttrByPath (splitString "." target) stylixOptions;
        disable = target: setAttrByPath (splitString "." target ++ ["enable"]) false;
      in
        foldl recursiveUpdate {} (map disable (filter exists targetsList));
    in {
      imports = [
        inputs.base16.nixosModule
        inputs.stylix.nixosModules.stylix
      ];

      options.modules.${namespace}.${name} = {
        enable = mkEnabledOption (mdDoc "theming");

        polarity = mkOption {
          type = types.str;
          default = "dark";
          description = "The polarity of the theme";
        };

        wallpaper = mkOption {
          type = types.path;
          default = defaultWallpaper;
          description = "The wallpaper to use";
        };

        scheme = mkOption {
          type = types.path;
          default = "${inputs.tt-schemes}/base16/material-darker.yaml";
          description = "The base16 scheme to use";
        };

        disabledTargets = mkOption {
          type = types.listOf types.str;
          default = [];
          description = "List of targets to disable in the theming module";
        };
      };

      config = mkIf cfg.enable (mkMerge [
        {
          scheme = {
            yaml = cfg.scheme;
            use-ifd = "always";
          };

          stylix = {
            enable = true;
            # shortcut: nixos-unstable's release (27.05) runs ahead of stylix master's (26.11); re-enable on a stable nixpkgs.
            enableReleaseChecks = false;
            base16Scheme = cfg.scheme;

            image = cfg.wallpaper;
            inherit (cfg) polarity;

            icons = {
              enable = true;
              package = mkDefault pkgs.kora-icon-theme;
              dark = mkDefault "kora";
              light = mkDefault "kora-light";
            };

            cursor = {
              name = "Bibata-Modern-Classic";
              package = pkgs.bibata-cursors;
              size = mkDefault 24;
            };

            fonts = {
              monospace = {
                package = pkgs.nerd-fonts.fira-code;
                name = "FiraCode Nerd Font Mono";
              };
            };

            opacity = {
              popups = 0.7;
              desktop = 0.3;
              terminal = 0.7;
              applications = 0.9;
            };

            targets = lib.recursiveUpdate {
              grub.useWallpaper = true;
              plymouth.logo = plymouthLogo;
              nvf.transparentBackground = true;
            } (createDisabledTargets cfg.disabledTargets options.stylix.targets or {});
          };
        }
        (mkIf homeManagerLoaded {
          home-manager.sharedModules = [
            ({options, ...}: {
              home.pointerCursor.enable = true;

              stylix = {
                enable = true;
                enableReleaseChecks = false;
                targets = lib.recursiveUpdate {
                  qt.platform = "qtct";
                  firefox.profileNames = ["default"];
                  zen-browser.profileNames = ["default"];
                  nvf.transparentBackground = true;
                  # shortcut: stylix still writes the renamed river.settings; re-enable once upstream targets river-classic.
                  river.enable = false;
                } (createDisabledTargets cfg.disabledTargets options.stylix.targets or {});
              };

              gtk = {
                iconTheme = {
                  name = mkDefault (
                    if cfg.polarity == "light"
                    then "kora-light"
                    else "kora"
                  );
                  package = mkDefault pkgs.kora-icon-theme;
                };
                gtk3.extraConfig = {
                  gtk-application-prefer-dark-theme = 1;
                };
                gtk4.extraConfig = {
                  gtk-application-prefer-dark-theme = 1;
                };
              };
            })
          ];
        })
      ]);
    };
}
