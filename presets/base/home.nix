{
  lib,
  config,
  inputs,
  osConfig,
  ...
}: {
  imports = [
    inputs.agenix.homeManagerModules.default
    inputs.ai.homeManagerModules.opencode
    inputs.ai.homeManagerModules.opencode1
    inputs.zed.homeManagerModules.default
  ];

  config = {
    home = {
      # Set state version
      stateVersion = lib.mkDefault osConfig.system.stateVersion;

      # Add local bin to PATH
      sessionPath = ["$HOME/.local/bin"];

      sessionVariables = {
        GNUPGHOME = "${config.xdg.dataHome}/gnupg";
        CUDA_CACHE_PATH = "${config.xdg.cacheHome}/nv";
      };

      shellAliases = {
        j = "just";
        wget = ''wget --hsts-file="${config.xdg.dataHome}/wget-hsts"'';
      };
    };

    # xresources predates preferXdgDirectories and needs saying twice.
    xresources.path = "${config.xdg.configHome}/xresources";

    programs = {
      # Allow home-manager to manage itself
      home-manager.enable = lib.mkDefault true;
      man.enable = lib.mkDefault false;
      # zsh, fish and nushell complete aliases on their own; bash needs the completer bound to `j`.
      bash.initExtra = ''
        eval "$(JUST_COMPLETE=bash just)"
        complete -o nospace -o bashdefault -o nosort -F _clap_complete_just j
      '';
    };

    # Use sd-switch to manage systemd services
    systemd.user.startServices = lib.mkDefault "sd-switch";

    # Configure the package manager
    xdg.configFile."nixpkgs/config.nix".source = ./nixpkgs.nix;

    # Disable manual
    manual.manpages.enable = lib.mkDefault false;
  };
}
