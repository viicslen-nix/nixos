{
  flake.modules.nixos.miami-bus-tracker = {
    config,
    lib,
    pkgs,
    ...
  }:
    with lib; let
      cfg = config.services.miami-bus-tracker;
      bins = pkgs.callPackage ./packages.nix {inherit (cfg) routeId direction stopId notifyMinutes activeTimeStart activeTimeEnd apiKeyFile mapZoom mapCenter;};
    in {
      options.services.miami-bus-tracker = {
        enable = mkEnabledOption "Miami-Dade Transit Bus Tracker";

        routeId = mkOption {
          type = types.str;
          default = "836";
          description = "The route ID to track.";
        };

        direction = mkOption {
          type = types.str;
          default = "1";
          example = "0";
          description = "Swiftly directionId of the route (\"0\" or \"1\"); miami-find-stop prints it next to each stop.";
        };

        stopId = mkOption {
          type = types.str;
          default = "3096";
          description = "The Stop ID to track; discover it with miami-find-stop.";
        };

        apiKeyFile = mkOption {
          type = types.str;
          example = literalExpression "config.age.secrets.swiftly-api-key.path";
          description = "File holding the Swiftly API key (bare, read at runtime); every user who gets the overlay must be able to read it.";
        };

        interval = mkOption {
          type = types.str;
          default = "5min";
          description = "How often to check for bus arrivals (systemd timer interval).";
        };

        notification = mkOption {
          type = types.bool;
          default = false;
          description = "Send a desktop notification when a bus is approaching.";
        };

        overlay = mkOption {
          type = types.bool;
          default = true;
          description = "Also pop up a corner map overlay with the live bus position (requires notification).";
        };

        notifyMinutes = mkOption {
          type = types.int;
          default = 5;
          description = "Notify when the next bus is within this many minutes.";
        };

        activeTimeStart = mkOption {
          type = types.str;
          default = "";
          example = "17:00";
          description = "Start of the active checking window (HH:MM, local time); empty checks at all times.";
        };

        activeTimeEnd = mkOption {
          type = types.str;
          default = "23:59";
          example = "23:00";
          description = "End of the active checking window (HH:MM); may be before the start to cross midnight.";
        };

        mapZoom = mkOption {
          type = types.float;
          default = 15.0;
          description = "Overlay map zoom level; street names only show from 15 up.";
        };

        mapCenter = mkOption {
          type = types.nullOr (types.submodule {
            options = {
              lat = mkOption {type = types.float;};
              lon = mkOption {type = types.float;};
            };
          });
          default = null;
          example = {
            lat = 25.7748;
            lon = -80.1961;
          };
          description = "Overlay map center; null centers on the stop.";
        };
      };

      config = mkIf cfg.enable {
        environment.systemPackages = [bins.tracker bins.findStop] ++ optional cfg.overlay bins.overlay;

        systemd = {
          services.miami-bus-notify = mkIf cfg.notification {
            description = "Send notification for approaching route ${cfg.routeId} bus";
            serviceConfig = {
              Type = "oneshot";
              ExecStart = "${bins.notify}/bin/miami-bus-notify";
            };
          };

          timers.miami-bus-notify = mkIf cfg.notification {
            description = "Timer for Miami Bus Notification";
            wantedBy = ["timers.target"];
            timerConfig = {
              OnBootSec = "1min";
              OnUnitActiveSec = cfg.interval;
              Unit = "miami-bus-notify.service";
            };
          };

          # Started by miami-bus-notify inside each user's session; it exits on its own once the bus is gone.
          user.services.miami-bus-overlay = mkIf (cfg.notification && cfg.overlay) {
            description = "Live map overlay for the approaching route ${cfg.routeId} bus";
            unitConfig.ConditionEnvironment = "WAYLAND_DISPLAY";
            serviceConfig.ExecStart = "${bins.overlay}/bin/miami-bus-overlay";
          };
        };
      };
    };
}
