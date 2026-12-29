{
  description = "Nixos config flake";

  inputs = {
    # Enable submodules
    self.submodules = true;

    # Linux-only systems list, used to strip x86_64-darwin from transitive
    # flake-parts flakes (nixpkgs 26.11 throws when its darwin set is evaluated).
    systems-linux.url = "github:nix-systems/default-linux";

    # Flake framework
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    # Real, not from omniflake: every subflake's treefmt-nix follows it.
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    omniflake = {
      url = "github:fzakaria/omniflake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Nixpkgs
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";

    # Lib
    viicslen-lib = {
      url = "path:./flakes/lib";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.treefmt-nix.follows = "treefmt-nix";
    };

    # Shell: zsh, tmux, starship, nushell and the rest, shared with the nix-on-droid phone config (viicslen-nix/android).
    home = {
      url = "path:./flakes/home";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        viicslen-lib.follows = "viicslen-lib";
        treefmt-nix.follows = "treefmt-nix";
        hunk.inputs.bun2nix.inputs.systems.follows = "systems-linux";
      };
    };
    laravel-sail = {
      url = "github:ariaieboy/laravel-sail";
      flake = false;
    };
    zjstatus = {
      url = "github:dj95/zjstatus";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # 1Password
    one-password-shell-plugins = {
      url = "github:1Password/shell-plugins";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Hyprland
    hyprland = {
      url = "path:./flakes/hyprland";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        viicslen-lib.follows = "viicslen-lib";
        treefmt-nix.follows = "treefmt-nix";
      };
    };

    # Niri
    niri = {
      url = "path:./flakes/niri";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        viicslen-lib.follows = "viicslen-lib";
        treefmt-nix.follows = "treefmt-nix";
      };
    };
    dms = {
      url = "path:./flakes/dms";
      inputs = {
        # Not "nixpkgs": dms tracks go_1_27 patch releases ahead of our pin.
        nixpkgs.follows = "nixpkgs-unstable";
        treefmt-nix.follows = "treefmt-nix";
        dank-pinentry.inputs.flake-parts.follows = "flake-parts";
      };
    };
    caelestia = {
      url = "github:caelestia-dots/shell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nilastia = {
      url = "github:ST-SARAVANAPRIYAN/Nilastia";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ignis = {
      url = "github:ignis-sh/ignis";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    noctalia = {
      url = "github:noctalia-dev/noctalia";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Ships no flake — the shell is an ignis config directory plus matugen templates.
    exo = {
      url = "github:debuggyo/Exo";
      flake = false;
    };
    ambxst = {
      url = "github:Axenide/Ambxst";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # AI harnesses: shared config, per-harness modules, and the opencode
    # packages and web service it absorbed.
    ai = {
      url = "path:./flakes/ai";
      inputs = {
        # Share this flake's omniflake so its home-manager is the same copy as
        # everything else, and no extra nodes are locked for it.
        omniflake.follows = "omniflake";
        nixpkgs.follows = "nixpkgs";
        packages.follows = "packages";
        llm-agents.follows = "llm-agents";
        viicslen-lib.follows = "viicslen-lib";
        treefmt-nix.follows = "treefmt-nix";
      };
    };

    # Private; each is fetched only when a host lists its preset.
    work = {
      url = "github:viicslen-nix/work";
      flake = false;
    };

    homelab = {
      url = "github:viicslen-nix/homelab";
      flake = false;
    };

    # Leave `nixpkgs` un-overridden — it is what keeps cache.numtide.com hitting.
    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.systems.follows = "systems-linux";
    };

    zed = {
      url = "path:./flakes/zed";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        packages.follows = "packages";
        treefmt-nix.follows = "treefmt-nix";
      };
    };

    # Leave nixvim on its own nixpkgs — its Neovim version moves ahead of the system's.
    nixvim = {
      url = "path:./flakes/nixvim";
      inputs = {
        packages.follows = "packages";
        treefmt-nix.follows = "treefmt-nix";
      };
    };

    packages = {
      url = "path:./flakes/packages";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        treefmt-nix.follows = "treefmt-nix";
        llm-agents.follows = "llm-agents";
      };
    };
    # Theming
    tt-schemes = {
      url = "github:tinted-theming/schemes";
      flake = false;
    };

    # Community packages
    gitura = {
      url = "github:gitura-app/gitura";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    litura = {
      url = "github:viicslen/litura";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Leave ghostty on its own nixpkgs — following ours makes every build a from-source zig build.
    ghostty.url = "github:ghostty-org/ghostty";
    lan-mouse = {
      url = "github:feschber/lan-mouse";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Leave tuicr on its own nixpkgs — pinning it to ours forces a cargo re-vendor crates.io 403s.
    tuicr.url = "github:agavra/tuicr";
    worktrunk = {
      url = "github:max-sixty/worktrunk";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Channel is the path: stable, preview or snapshot (stable has no release yet).
    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/preview.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs @ {flake-parts, ...}: let
    inherit (inputs.nixpkgs) lib;

    caches = import ./caches.nix {inherit lib;};

    omniInputs = inputs.viicslen-lib.lib.omni.mkInputs {
      inherit (inputs) omniflake;
      inherit (caches) ownNixpkgs;

      # `flakes` is the loader's own set — don't swap `home-manager` for an input, there is none.
      overrides = flakes: {
        inherit (inputs) flake-parts;
        inherit (flakes) home-manager;
        systems = inputs.systems-linux;
      };

      # Right-hand side is the *repository* name, not ours; find it with `just omniflake-search <term>`.
      mapping = {
        agenix = "agenix";
        base16 = "base16-nix";
        disko = "disko";
        git-hooks = "git-hooks-nix";
        home-manager = "home-manager";
        impermanence = "impermanence";
        jovian = "jovian-nixos";
        nix-alien = "nix-alien";
        nix-cachyos-kernel = "nix-cachyos-kernel";
        nix-vite-plus = "nix-vite-plus";
        nixos-generators = "nixos-generators";
        nixos-hardware = "nixos-hardware";
        nixos-wsl = "nixos-wsl";
        nixpkgs-wayland = "nixpkgs-wayland";
        nur = "nur";
        plasma-manager = "plasma-manager";
        stylix = "stylix";
        vscode-server = "nixos-vscode-server";
        zen-browser = "zen-browser-flake";
      };
    };
  in
    flake-parts.lib.mkFlake {inputs = inputs // omniInputs;} {
      # Keep `recursive = false` — a nested directory is imported by the part that owns it.
      imports = inputs.viicslen-lib.lib.umport {
        path = ./parts;
        recursive = false;
      };
    };

  # Generated from caches.nix by `just sync-caches` — do not edit by hand.
  nixConfig = {
    # BEGIN generated from caches.nix
    extra-substituters = [
      "https://ghostty.cachix.org"
      "https://hyprland.cachix.org"
      "https://cache.lantian.pub/lantian"
      "https://nix-community.cachix.org"
      "https://cache.nixos-cuda.org"
      "https://nixpkgs-wayland.cachix.org"
      "https://cache.numtide.com"
      "https://pi.cachix.org"
      "https://viicslen-nix.cachix.org"
    ];
    extra-trusted-public-keys = [
      "ghostty.cachix.org-1:QB389yTa6gTyneehvqG58y0WnHjQOqgnA+wBnpWWxns="
      "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
      "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
      "nixpkgs-wayland.cachix.org-1:3lwxaILxMRkVhehr5StQprHdEo4IrE8sRho9R9HOLYA="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "pi.cachix.org-1:lGeoGJaZ5ZDabuRzkcD5EBTNnDM4HJ1vqeOxlWk1Flk="
      "viicslen-nix.cachix.org-1:4Ts2m4uHyGKtWs9XDSesqjw3MIOQsOo1EOdxNVLRfpE="
    ];
    # END generated
  };
}
