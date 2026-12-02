{
  flake.modules.homeManager.rex = {
    lib,
    config,
    inputs,
    ...
  }: let
    cfg = config.modules.programs.rex;
  in {
    imports = [inputs.rex.homeManagerModules.default];

    options.modules.programs.rex.enable = lib.mkEnabledOption "Rex";

    config = lib.mkIf cfg.enable {
      # Keep off: it writes ~/.terminfo; the user profile already puts the entry on TERMINFO_DIRS.
      programs.rex.terminfo = false;
      services.rex.enable = true;
    };
  };
}
