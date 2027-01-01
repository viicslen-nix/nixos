{
  lib,
  pkgs,
  config,
  inputs,
  osConfig,
  homeModules,
  ...
}: let
  desktop = osConfig.modules.presets.desktop.enable;
  gitura =
    if desktop
    then pkgs.inputs.gitura.default
    else pkgs.inputs.gitura.bridge;
  gituraServer = "https://gitura.neoscode.com";

  phpWithExtensions = pkgs.php.buildEnv {
    extensions = {
      enabled,
      all,
    }:
      enabled
      ++ (with all; [
        xdebug
        imagick
        redis
      ]);
    extraConfig = ''
      memory_limit=-1
      max_execution_time=0
    '';
  };
in {
  imports = [
    homeModules.programs.hunk
    homeModules.programs.tinkerwell
    homeModules.programs.k9s
    homeModules.programs.krr
  ];

  age.secrets.intelephense = {
    file = ../../secrets/intelephense/licence.age;
    path = "${config.xdg.configHome}/intelephense/global/licence.txt";
  };

  programs = {
    # mkAfter keeps it after the shared zsh module's fzf-tab.
    zsh.plugins = lib.mkAfter [
      {
        name = "laravel-sail";
        src = inputs.laravel-sail;
        file = "laravel-sail.plugin.zsh";
      }
    ];

    git.settings = {
      commit.gpgSign = true;
      gpg.format = "ssh";
      diff.tool = "diffbandit";
      merge.tool = "diffbandit";
      difftool = {
        prompt = false;
        diffbandit.cmd = ''diffbandit diff "$LOCAL" "$REMOTE"'';
      };
      # Never set trustExitCode: quitting an unresolved merge exits 0.
      mergetool.diffbandit.cmd = ''diffbandit merge "$BASE" "$LOCAL" "$REMOTE" "$MERGED"'';
    };

    jujutsu.settings.merge-tools.diffbandit = {
      diff-args = ["diff" "$left" "$right"];
      edit-args = ["edit" "$left" "$right"];
      merge-args = ["merge" "$base" "$left" "$right" "$output"];
    };

    lazygit = {
      enable = true;
      settings.git.diffRenderers = [
        {
          name = "diffbandit";
          colorArg = "never";
          # --cells: 0.3.0 prints Kitty graphics as text inside lazygit.
          command = "diffbandit pager --cells --{{colorScheme}} --width={{width}}";
        }
        {
          type = "rawGit";
          name = "default";
        }
      ];
    };
  };

  home = {
    file."Projects/AGENTS.md".source = ./projects-AGENTS.md;
    sessionVariables = {
      GITURA_SERVER = gituraServer;
      GOPATH = "${config.xdg.dataHome}/go";
      GOMODCACHE = "${config.xdg.cacheHome}/go/mod";
      GOBIN = "${config.home.homeDirectory}/.local/bin";
      CARGO_HOME = "${config.xdg.dataHome}/cargo";
      RUSTUP_HOME = "${config.xdg.dataHome}/rustup";
      NPM_CONFIG_USERCONFIG = "${config.xdg.configHome}/npm/npmrc";
      NPM_CONFIG_CACHE = "${config.xdg.cacheHome}/npm";
      NPM_CONFIG_INIT_MODULE = "${config.xdg.configHome}/npm/config/npm-init.js";
      NPM_CONFIG_LOGS_DIR = "${config.xdg.stateHome}/npm/logs";
      BUN_INSTALL = "${config.xdg.dataHome}/bun";
      KUBECONFIG = "${config.xdg.configHome}/kube/config";
      KUBECACHEDIR = "${config.xdg.cacheHome}/kube";
      DOCKER_CONFIG = "${config.xdg.configHome}/docker";
      ANSIBLE_HOME = "${config.xdg.dataHome}/ansible";
      DOTNET_CLI_HOME = "${config.xdg.dataHome}/dotnet";
      ANDROID_USER_HOME = "${config.xdg.dataHome}/android";
      AWS_SHARED_CREDENTIALS_FILE = "${config.xdg.configHome}/aws/credentials";
      AWS_CONFIG_FILE = "${config.xdg.configHome}/aws/config";
      OCI_CLI_CONFIG_FILE = "${config.xdg.configHome}/oci/config";
      WAKATIME_HOME = "${config.xdg.configHome}/wakatime";
      MYSQL_HISTFILE = "${config.xdg.stateHome}/mysql_history";
      CHECKPOINT_DISABLE = "1";
      TF_PLUGIN_CACHE_DIR = "${config.xdg.cacheHome}/terraform/plugin-cache";
    };
    shellAliases = {
      k = "kubectl";
      kga = "kubectl get all";
      kgp = "kubectl get pods";
      kdp = "kubectl describe pod";
      kcuc = "kubectl config use-context";
      krr = "kubectl rollout restart";

      dep = "vendor/bin/dep";

      sail = "vendor/bin/sail";
      s = "vendor/bin/sail";
      sud = "vendor/bin/sail up -d";
      sdown = "vendor/bin/sail down";
      art = "vendor/bin/sail artisan";
      sa = "vendor/bin/sail artisan";
      sc = "vendor/bin/sail composer";
      sp = "vendor/bin/sail php";
      sn = "vendor/bin/sail npm";
      st = "vendor/bin/sail tinker";
      sd = "vendor/bin/sail debug";
      sda = "vendor/bin/sail debug artisan";
    };
  };

  home.packages = with pkgs;
    [
      # Toolchains
      libgcc
      gcc13
      zig
      bc
      gnumake
      cmake
      pkg-config
      phpWithExtensions
      phpWithExtensions.packages.composer
      pkgs.inputs.packages.php.pun
      nodejs_22
      node-gyp
      bun
      # vite+ ("The Unified Toolchain for the Web"); binary is `vp`.
      # Not in nixpkgs — reached through omniflake's index.
      pkgs.inputs.nix-vite-plus.default
      # Agents crop and convert screenshots with these.
      (python3.withPackages (ps: [ps.pillow ps.pyyaml]))
      imagemagick
      uv
      go
      gosec
      devbox

      # Audio
      opus-tools
      opusfile
      opustags

      # Git
      delta
      glab
      gh-dash
      act
      pkgs.inputs.tuicr.default
      pkgs.inputs.packages.diffbandit
      pkgs.inputs.packages.scripts.git-carve-submodule

      # Nix
      nix-alien
      nix-init
      graphviz

      # Infra
      kubectl
      kubernetes-helm
      cloudflared
      wrangler
      unstable.cf
      pkgs.inputs.packages.blacksmith
      pkgs.inputs.packages.laravel.cli
      pkgs.inputs.packages.laravel.cloud-cli
      atlas
      percona-toolkit
      awscli2
      gitura
    ]
    ++ import ./scripts.nix {inherit pkgs;}
    ++ lib.optionals desktop [
      # Editors
      # jetbrains-toolbox
      unstable.code-cursor-fhs

      # Databases & APIs
      dbeaver-bin
      insomnia
      postman
      pkgs.inputs.packages.app-images.responsively

      # Git
      github-desktop
      sublime-merge

      # Infra
      lens

      # AI
      pkgs.inputs.llm-agents.claude-desktop
      pkgs.inputs.llm-agents.opencode-desktop
      pkgs.inputs.packages.github.copilot-desktop
    ];

  modules.programs = {
    shellProfile.signingKey = osConfig.age.secrets.git-signing-key.path;
    zed.enable = desktop;
    tinkerwell.enable = desktop;
    worktrunk.review.enable = desktop;
    ai = {
      mcps.gitura = {
        command = lib.getExe gitura;
        args = ["mcp" "--server" gituraServer];
      };
      skills = inputs.self.lib.skills.selectFromInput inputs.gitura [
        "skills/gitura-grill"
        "skills/gitura-guided-review"
        "skills/gitura-inbox"
        "skills/gitura-review-replies"
      ];
    };
    t3code = {
      enable = true;
      serve.enable = true;
      package = pkgs.inputs.packages.t3code.nightly;
      stateDir = "${config.xdg.dataHome}/t3code";
    };
    k9s.enable = true;
    krr = {
      enableK9sIntegration = true;
      package = pkgs.inputs.packages.kubernetes.krr;
    };
  };
}
