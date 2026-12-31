{
  lib,
  modulesPath,
  ...
}: let
  # git+https, not github: — the tarball fetcher drops the submodules every path: input needs.
  flake = "git+https://github.com/viicslen-nix/nixos";
in {
  imports = [
    "${modulesPath}/virtualisation/proxmox-lxc.nix"
  ];

  proxmoxLXC.manageHostName = true;

  networking = {
    hostName = "agents";
    # proxmox-lxc hands the interface to networkd; NetworkManager would fight it.
    networkmanager.enable = lib.mkForce false;
  };

  services.tailscale = {
    enable = true;
    extraUpFlags = ["--ssh"];
    # `tailscale serve` from the t3code user service needs operator rights.
    extraSetFlags = ["--operator=neoscode"];
  };

  modules = {
    programs.mkcert.domains = ["*.agents.mylisterhub.test"];
    containers = {
      centrifugo.host = "centrifugo.agents.mylisterhub.test";
      soketi.host = "soketi.agents.mylisterhub.test";
    };
  };

  # One build at a time: t3code's vite build alone nearly fills the container's 8G.
  nix.settings.max-jobs = 1;

  programs = {
    nh.flake = flake;
    # Not modules.programs.ld: its desktop library list has no use on a headless box.
    nix-ld.enable = true;
  };
  environment.sessionVariables.NH_FLAKE = flake;

  system.autoUpgrade = {
    enable = true;
    flake = "${flake}#agents";
    flags = ["--refresh"];
    dates = "04:00";
    allowReboot = false;
  };
}
