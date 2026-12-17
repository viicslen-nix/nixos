{
  lib,
  pkgs,
  ...
}: let
  orcaslicer-mcp = pkgs.inputs.packages.python.orcaslicer-mcp;

  # DMABUF: WebKitGTK's DMA-BUF renderer leaves the Device tab blank on NVIDIA.
  # DPI_SCALE: Orca sizes its whole UI from the GTK font, which stylix sets to 12pt.
  orca-slicer = pkgs.symlinkJoin {
    name = "orca-slicer-${pkgs.orca-slicer.version}";
    paths = [pkgs.orca-slicer];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/orca-slicer \
        --set WEBKIT_DISABLE_DMABUF_RENDERER 1 \
        --set GDK_DPI_SCALE 0.75
    '';
  };
in {
  home.packages = with pkgs; [
    rpi-imager
    orca-slicer
    platformio
    local.betterbird
    whatsapp-electron
    headsetcontrol
  ];

  modules.programs.ai = {
    mcps.orcaslicer.command = lib.getExe orcaslicer-mcp;
    skills.orcaslicer-mcp = orcaslicer-mcp.skill;
    integrations.print3d = {
      enable = true;
      organic.enable = true;
    };
  };

  modules.programs.t3code.serve.tailscaleServe = true;

  services.tailscale-systray = {
    enable = true;
    theme = "dark:nobg";
  };
}
