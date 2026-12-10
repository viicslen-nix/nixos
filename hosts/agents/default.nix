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
  };

  modules = {
    programs.mkcert.domains = ["*.agents.mylisterhub.test"];
    containers = {
      centrifugo.host = "centrifugo.agents.mylisterhub.test";
      soketi.host = "soketi.agents.mylisterhub.test";
    };
  };

  # The T3 Code server is a user unit; it must run with nobody logged in.
  users.users.neoscode.linger = true;

  # One build at a time: t3code's vite build alone nearly fills the container's 8G.
  nix.settings.max-jobs = 1;

  programs.nh.flake = flake;
  environment.sessionVariables.NH_FLAKE = flake;

  system.autoUpgrade = {
    enable = true;
    flake = "${flake}#agents";
    flags = ["--refresh"];
    dates = "04:00";
    allowReboot = false;
  };
}
