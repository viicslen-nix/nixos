{lib, ...}: {
  modules.programs = {
    # Keep null: gh must own a writable hosts.yml here.
    gh.user = lib.mkForce null;
    ai.integrations.agent-desktop.enable = true;
  };

  programs.starship.settings.hostname.disabled = lib.mkForce false;
}
