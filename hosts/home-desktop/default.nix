{
  lib,
  pkgs,
  inputs,
  nixosModules,
  diskoLayouts,
  ...
}:
with lib; {
  imports = [
    inputs.disko.nixosModules.disko
    (diskoLayouts.btrfs-lvm {device = "/dev/disk/by-uuid/2da72401-b2b8-4a0d-8324-fd474124f51e";})
    ./hardware.nix

    nixosModules.boot.refind
    nixosModules.hardware.intel
    nixosModules.hardware.nvidia
    nixosModules.hardware.razer
    nixosModules.functionality.gaming
    nixosModules.containers.comfyui
  ];

  services = {
    displayManager.defaultSession = "niri";
    udev.packages = [pkgs.platformio-core.udev pkgs.headsetcontrol];
    tailscale = {
      enable = true;
      openFirewall = true;
      extraUpFlags = ["--ssh"];
    };

    # Literal tailnet IPs: dnsmasq cannot alias to a MagicDNS name.
    dnsmasq.settings.address = [
      "/agents.mylisterhub.test/100.124.134.7"
      "/work.mylisterhub.test/100.115.96.31"
    ];
  };

  boot = {
    binfmt.emulatedSystems = ["aarch64-linux"];
    kernelPackages = pkgs.cachyosKernels.linuxPackages-cachyos-latest;

    loader.efi.canTouchEfiVariables = false;
  };

  networking = {
    hostId = "86f2c355";
    hostName = "home-desktop";
  };

  users.users.neoscode.extraGroups = ["dialout"];

  # Extra routers, not `host`: existing worktrees still use the `.local` names.
  virtualisation.oci-containers.containers = genAttrs ["centrifugo" "soketi"] (name: {
    extraOptions = inputs.self.lib.containers.mkTraefikLabels {
      name = "${name}-home";
      host = "${name}.home.mylisterhub.test";
      service = name;
    };
  });

  modules = {
    boot.refind.enable = true;
    hardware.nvidia.latest = true;
    programs.mkcert.domains = ["*.home.mylisterhub.test"];

    desktop = {
      niri.enable = true;
      hyprland.enable = true;
    };

    containers.settings = {
      backend = "podman";
      userns = "auto";
      storageDriver = "btrfs";
    };
  };
}
