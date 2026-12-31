{
  lib,
  pkgs,
  ...
}: {
  home.packages = [pkgs.whatsapp-electron];

  dconf.settings = {
    "org/gnome/shell/extensions/arcmenu" = {
      menu-button-border-color = lib.hm.gvariant.mkTuple [true "transparent"];
      menu-button-border-radius = lib.hm.gvariant.mkTuple [true 10];
    };
  };

  modules.programs.t3code.serve = {
    tailscaleServe = true;
    # Not 443: tailscaled would take it from Traefik for every Tailnet client.
    tailscaleServePort = 8443;
  };

  services.tailscale-systray = {
    enable = true;
    theme = "dark:nobg";
  };
}
