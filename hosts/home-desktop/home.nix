{pkgs, ...}: let
  # DMABUF: WebKitGTK's DMA-BUF renderer leaves the Device tab blank on NVIDIA.
  # DPI_SCALE: Orca sizes its whole UI from the GTK font, which stylix sets to 12pt.
  wrapOrca = package:
    pkgs.symlinkJoin {
      inherit (package) name;
      paths = [package];
      nativeBuildInputs = [pkgs.makeWrapper];
      postBuild = ''
        wrapProgram $out/bin/${package.meta.mainProgram} \
          --set WEBKIT_DISABLE_DMABUF_RENDERER 1 \
          --set GDK_DPI_SCALE 0.75
      '';
    };
in {
  home.packages = with pkgs; [
    rpi-imager
    (wrapOrca orca-slicer)
    (wrapOrca pkgs.inputs.packages.orca-slicer.nightly)
    platformio
    local.betterbird
    whatsapp-electron
    headsetcontrol
  ];

  modules.programs.ai = {
    integrations.print3d = {
      enable = true;
      organic.enable = true;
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
