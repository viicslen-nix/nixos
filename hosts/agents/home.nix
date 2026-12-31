{lib, ...}: {
  modules.programs = {
    # Keep null: gh must own a writable hosts.yml here.
    gh.user = lib.mkForce null;
    ai.integrations.agent-desktop.enable = true;
    t3code.serve = {
      tailscaleServe = true;
      # Not 443: tailscaled would take it from Traefik for every Tailnet client.
      tailscaleServePort = 8443;
    };
  };
}
