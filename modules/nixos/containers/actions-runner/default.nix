{
  flake.modules.nixos.actions-runner = {
    lib,
    pkgs,
    config,
    inputs,
    ...
  }:
    with lib; let
      name = "actions-runner";
      namespace = "containers";

      cfg = config.modules.${namespace}.${name};

      inherit (inputs.self.lib.containers) idmap;

      mkRunner = i: suffix: {
        name = "${name}${suffix}";
        runnerName = "${config.networking.hostName}${suffix}";
        dataDir = "/var/lib/${name}${suffix}";
        # shortcut: assumes 8 threads per runner fit the host; podman refuses to start a runner past that.
        cpuset = "${toString (i * 8)}-${toString (i * 8 + 7)}";
      };

      # Runner 1 keeps the unsuffixed names so its existing registration survives.
      orgRunners = genList (i: mkRunner i (optionalString (i > 0) "-${toString (i + 1)}")) cfg.count;
      # Named after the repo, not numbered: raising `count` must not hand them another runner's registration.
      repoRunners = imap0 (i: repo: mkRunner (cfg.count + i) "-${replaceStrings ["/"] ["-"] repo}" // {inherit repo;}) (cfg.repos ++ cfg.engineRepos);
      runners = orgRunners ++ repoRunners;
      # Jobs with the engine socket are root on this host.
      hasEngine = r: !(r ? repo) || elem r.repo cfg.engineRepos;

      image = "localhost/actions-runner:mlh";
      # Jobs call these from the runner container itself, unlike the hosted runners that ship them.
      containerfile = pkgs.writeTextDir "Containerfile" ''
        FROM docker.io/myoung34/github-runner:ubuntu-noble
        RUN apt-get update \
          && apt-get install -y --no-install-recommends mariadb-client libvips42t64 sudo \
          && rm -rf /var/lib/apt/lists/*
      '';
    in {
      options.modules.${namespace}.${name} = {
        enable = mkEnabledOption (mdDoc name);

        org = mkOption {
          type = types.str;
          example = "FmTod";
          description = "GitHub organization the runner registers against.";
        };

        labels = mkOption {
          type = types.str;
          default = "mlh-local";
          description = "Comma-separated runner labels.";
        };

        count = mkOption {
          type = types.ints.positive;
          default = 1;
          description = "Number of runners registered from this host, each running one job at a time.";
        };

        repos = mkOption {
          type = types.listOf (types.strMatching "[^/]+/[^/]+");
          default = [];
          example = ["FmTod2/mylisterhub-cloud-config"];
          description = ''
            Repositories, in any organization, that each get one extra runner only
            they can use. These runners have no access to the container engine.
          '';
        };

        engineRepos = mkOption {
          type = types.listOf (types.strMatching "[^/]+/[^/]+");
          default = [];
          example = ["FmTod2/mylisterhub-admin-app"];
          description = ''
            Like `repos`, but with access to the container engine, for repositories
            that build images. Everyone who can push to one is root on this host.
          '';
        };
      };

      config = mkIf cfg.enable {
        systemd = {
          tmpfiles.rules =
            concatMap (r: [
              "d ${r.dataDir} 0700 root root -"
              "d ${r.dataDir}/config 0700 root root -"
              "d ${r.dataDir}/work 0755 root root -"
            ])
            runners;

          services =
            {
              actions-runner-image = {
                description = "Build the actions-runner image";
                # Org runners only: a changed image unit restarts, and takes every runner requiring it down mid-job.
                before = map (r: "podman-${r.name}.service") orgRunners;
                requiredBy = map (r: "podman-${r.name}.service") orgRunners;
                path = [config.virtualisation.podman.package];
                serviceConfig = {
                  Type = "oneshot";
                  RemainAfterExit = true;
                };
                script = "podman build --pull=newer -t ${image} ${containerfile}";
              };
            }
            // listToAttrs (map (r:
              nameValuePair "podman-${r.name}" ({restartTriggers = [containerfile];}
                // optionalAttrs (r ? repo) {
                  after = ["actions-runner-image.service"];
                  requires = ["actions-runner-image.service"];
                }))
            runners);
        };

        virtualisation.oci-containers.containers = listToAttrs (map (r:
          nameValuePair r.name {
            inherit image;
            environment =
              {
                RUNNER_NAME = r.runnerName;
                LABELS = cfg.labels;
                CONFIGURED_ACTIONS_RUNNER_FILES_DIR = "/runner/config";
                DISABLE_AUTOMATIC_DEREGISTRATION = "true";
                # Must match the host path: service and action containers are siblings on the host engine.
                RUNNER_WORKDIR = "${r.dataDir}/work";
              }
              // (
                if r ? repo
                then {
                  RUNNER_SCOPE = "repo";
                  REPO_URL = "https://github.com/${r.repo}";
                }
                else {
                  RUNNER_SCOPE = "org";
                  ORG_NAME = cfg.org;
                }
              );
            # RUNNER_TOKEN=<registration token>; only read on first registration.
            environmentFiles = ["${r.dataDir}/token.env"];
            volumes =
              if hasEngine r
              then [
                "/run/podman/podman.sock:/var/run/docker.sock"
                "${r.dataDir}/config:/runner/config"
                "${r.dataDir}/work:${r.dataDir}/work"
              ]
              else [
                "${r.dataDir}/config:/runner/config${idmap config}"
                "${r.dataDir}/work:${r.dataDir}/work${idmap config}"
              ];
            extraOptions = let
              memory =
                if hasEngine r
                then "4g"
                else "2g";
            in [
              # Job services publish on the host; steps reach them via 127.0.0.1.
              "--network=${
                if hasEngine r
                then "host"
                else "local"
              }"
              "--memory=${memory}"
              # Equal to --memory: no swap, so a runaway job is OOM-killed instead of thrashing the host.
              "--memory-swap=${memory}"
              # A cpuset, not --cpus: ParaTest sizes `pest --parallel` from CPU affinity, and 32 workers overrun --memory.
              "--cpuset-cpus=${r.cpuset}"
            ];
            log-driver = config.modules.containers.settings.log-driver;
          })
        runners);
      };
    };
}
