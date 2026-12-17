# Rebuild tooling for this repo, loaded by .envrc.
{pkgs ? import <nixpkgs> {}}:
pkgs.mkShellNoCC {
  packages = with pkgs; [
    just
    # A command, not an alias: direnv exports only environment variables.
    (writeShellScriptBin "j" ''exec just "$@"'')
    nh
    nix-output-monitor
    dix
    git
    jq
  ];
  shellHook = ''
    b=$'\e[1;36m' c=$'\e[33m' d=$'\e[2m' r=$'\e[0m'
    cat <<EOF

    ''${b}nixos rebuild shell''${r}  ''${d}(j = just)''${r}
      ''${c}just upgrade [switch|boot|test]''${r}   ''${d}rebuild this host with nh''${r}
      ''${c}just deploy HOST [switch|boot]''${r}    ''${d}rebuild a remote host''${r}
      ''${c}just build HOST''${r}                   ''${d}build a host without activating''${r}
      ''${c}just update | update-input X''${r}      ''${d}bump flake inputs''${r}
      ''${c}just history | clean | gc''${r}         ''${d}generations and store cleanup''${r}
      ''${c}just inventory [HOST]''${r}             ''${d}what a host installs, and where from''${r}
      ''${c}just --list''${r}                       ''${d}everything else''${r}

    EOF
  '';
}
