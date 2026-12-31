{
  config,
  inputs,
  lib,
  pkgs,
  nixosModules,
  ...
}:
with lib; {
  imports = [
    # Include the results of the hardware scan.
    ./hardware.nix

    nixosModules.hardware.intel
    nixosModules.hardware.nvidia
    nixosModules.hardware.razer
    nixosModules.containers.vitess
    nixosModules.containers.actions-runner
    nixosModules.features.miami-bus-tracker
    nixosModules.features.macos-vm
  ];

  boot.loader.efi.canTouchEfiVariables = true;

  # Group-readable: the bus overlay reads it as whichever user is logged in.
  age.secrets.swiftly-api-key = {
    file = ../../secrets/swiftly/api-key.age;
    group = "users";
    mode = "0440";
  };

  networking = {
    hostName = "dostov-dev";
  };

  # Don't raise these or set cores = 0 — 31G cannot feed 32 threads of compiler.
  nix.settings = {
    max-jobs = lib.mkDefault 4;
    cores = lib.mkDefault 8;
  };

  # Extra routers, not `host`: existing worktrees still use the `.local` names.
  virtualisation.oci-containers.containers = genAttrs ["centrifugo" "soketi"] (name: {
    extraOptions = inputs.self.lib.containers.mkTraefikLabels {
      name = "${name}-work";
      host = "${name}.work.mylisterhub.test";
      service = name;
    };
  });

  users.users = {
    dostov = {
      isNormalUser = true;
      description = "dostov";
      extraGroups = ["networkmanager" "wheel" "wireshark"];
    };

    neoscode = {
      extraGroups = ["wireshark"];
      openssh.authorizedKeys.keys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOaNSsNMlFN0+bSryhAdcS38d0Egk/M3SvzP4Yb4Wf4H dostov@dostov-dev"
      ];
    };
  };

  services = {
    # Keep both BT adapters (TP-Link, onboard RTL8851BE) out of USB autosuspend.
    udev.extraRules = ''
      ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="2357", ATTR{idProduct}=="0604", ATTR{power/control}="on"
      ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="0489", ATTR{idProduct}=="e112", ATTR{power/control}="on"
    '';

    tailscale = {
      enable = true;
      openFirewall = true;
      extraUpFlags = ["--ssh"];
      # `tailscale serve` from the t3code user service needs operator rights.
      extraSetFlags = ["--operator=neoscode"];
    };

    # Literal tailnet IPs: dnsmasq cannot alias to a MagicDNS name.
    dnsmasq.settings.address = [
      "/agents.mylisterhub.test/100.124.134.7"
      "/home.mylisterhub.test/100.66.178.105"
    ];

    displayManager = {
      defaultSession = "niri";
      gdm.enable = false;
    };

    miami-bus-tracker = {
      enable = true;
      stopId = "590"; # SE 1 ST & 1 AV
      routeId = "836";
      direction = "1"; # to Dolphin Park & Ride
      apiKeyFile = config.age.secrets.swiftly-api-key.path;
      notification = true;
      notifyMinutes = 10;
      activeTimeStart = "16:30";
      activeTimeEnd = "20:00";
      mapZoom = 15.2;
      mapCenter = {
        lat = 25.77475;
        lon = -80.19615;
      };
    };

    openssh = {
      enable = true;
      startWhenNeeded = true;
      settings = {
        PasswordAuthentication = false;
        AllowUsers = ["neoscode"];
      };
    };

    ollama = {
      enable = true;
      package = pkgs.ollama-cuda;
      loadModels = ["qwen3.5:9b"];
      environmentVariables = {
        OLLAMA_FLASH_ATTENTION = "1";
        OLLAMA_CONTEXT_LENGTH = "8192";
        OLLAMA_KV_CACHE_TYPE = "q8_0";
      };
    };
  };

  programs = {
    wireshark.enable = true;
  };

  # The 6605DN is IPP 1.1 only, so `model = "everywhere"` cannot drive it — it needs this PPD.
  services.printing.drivers = [
    (pkgs.runCommand "xerox-wc6605dn-ppd" {} ''
      install -Dm444 ${./xerox-wc6605dn.ppd} $out/share/cups/model/Xerox-WorkCentre-6605DN.ppd
    '')
  ];

  hardware.printers = {
    ensurePrinters = [
      {
        name = "Xerox-WorkCentre-6605DN";
        location = "Office";
        # Raw PDL port, not ipp:// — this firmware's IPP stack drops Get-Printer-Attributes.
        # mDNS name, not the DHCP address: it is derived from the MAC and never moves.
        deviceUri = "socket://XRX9C934E127ECD.local:9100";
        model = "Xerox-WorkCentre-6605DN.ppd";
      }
    ];
    ensureDefaultPrinter = "Xerox-WorkCentre-6605DN";
  };

  environment.systemPackages = with pkgs; [
    # Windows
    winboat
    freerdp
    iptables

    wireshark
  ];

  # Not programs.chromium.extraOpts: that would put Chrome and Chromium under policy too.
  environment.etc."brave/policies/managed/extra.json".text = builtins.toJSON {
    BraveRewardsDisabled = true;
    BraveWalletDisabled = true;
    BraveVPNDisabled = true;
    BraveNewsDisabled = true;
    BraveTalkDisabled = true;
    BraveAIChatEnabled = false;
    BraveStatsPingEnabled = false;
    BraveP3AEnabled = false;
    BraveWebDiscoveryEnabled = false;
  };

  modules = {
    desktop = {
      niri.enable = true;

      hyprland = {
        enable = true;
        layout = "scrolling";
      };

      monitors = {
        DP-2.rotation = 90;
        DP-1.position = {
          x = 1080;
          y = 635;
        };
      };
    };

    features.macos-vm.instances = {
      tahoe = {
        release = "tahoe";
        display = 0;
      };
      sequoia = {
        release = "sequoia";
        display = 1;
        gpu = true;
      };
    };

    containers.settings = {
      backend = "podman";
      userns = "auto";
    };

    containers.actions-runner = {
      enable = true;
      org = "FmTod";
      count = 2;
      repos = ["FmTod2/mylisterhub-cloud-config"];
      engineRepos = ["FmTod2/mylisterhub-admin-app"];
    };

    core.theming.disabledTargets = ["chromium"];

    programs = {
      mkcert.domains = [
        "*.work.mylisterhub.test"
        "erpnext.test"
        "selldiam.test"
      ];
    };
  };
}
