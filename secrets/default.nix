let
  sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIVQJb4vtkKXIrgE440ywBqMLNKZvbLEbT7G5WEFIvL+";
in {
  "restic/env.age".publicKeys = [sshKey];
  "restic/password.age".publicKeys = [sshKey];
  "github/runner.age".publicKeys = [sshKey];
  # OpenSSH private key of the 1Password commit-signing key.
  "github/signing-key.age".publicKeys = [sshKey];
  # Just the PAT. Both file formats nix needs are shaped from it at
  # activation (see the base preset).
  "github/nix-token.age".publicKeys = [sshKey];
  "intelephense/licence.age".publicKeys = [sshKey];
  "avante/anthropic-api-key.age".publicKeys = [sshKey];
  # Dotenv (`STITCH_API_KEY=…`) — mcp-gateway reads it as an `env_files` entry.
  "stitch/api-key.age".publicKeys = [sshKey];
  "cliproxyapi/api-key.age".publicKeys = [sshKey];
  "swiftly/api-key.age".publicKeys = [sshKey];
  # Dotenv `BIFROST_VK_PERSONAL=…`: the gateway LXC's Bifrost key for the personal accounts (work's is in the work repo).
  "bifrost/personal-vk.age".publicKeys = [sshKey];
}
