{
  flake.modules.nixos.print3d = {
    inputs,
    lib,
    pkgs,
    config,
    options,
    ...
  }:
    with lib; let
      inherit (inputs.self.lib.containers) idmap;

      name = "print3d";
      namespace = "features";

      cfg = config.modules.${namespace}.${name};
      homeManagerLoaded = options ? home-manager;
      uv = getExe pkgs.uv;
      comfyPort = 8188;

      # Loupe needs mcp<2 (nixpkgs has 2.x) and breaks under `uvx`, which unpacks its bundled scripts inside uv's cache.
      loupeSrc = pkgs.fetchzip {
        url = "https://files.pythonhosted.org/packages/py3/l/loupe-cad/loupe_cad-1.0.2-py3-none-any.whl";
        extension = "zip";
        stripRoot = false;
        hash = "sha256-YM0T4RZ18r+PaCbWdw8vP7bkNpoIxo6igE8g4GR8LDA=";
      };

      functionalMcps = {
        build123d = {
          command = uv;
          args = ["tool" "run" "--python" "3.12" "build123d-mcp@0.3.92"];
        };
        loupe = {
          command = uv;
          args = ["run" "--no-project" "--python" "3.12" "--with" "mcp>=1.2,<2" "python" "-c" "from loupe_cad.loupe_mcp import main; main()"];
          # Each Loupe tool shells out to `uv run <script>.py`.
          env = {
            PYTHONPATH = "${loupeSrc}";
            PATH = "${pkgs.uv}/bin";
          };
        };
      };

      organicMcps.comfyui = {
        command = uv;
        args = ["tool" "run" "--python" "3.12" "--from" "comfy-mcp==0.13.0" "--with" "comfy-cli==1.32.0" "comfy-mcp"];
        env.COMFYUI_URL = "http://127.0.0.1:${toString comfyPort}";
      };
    in {
      options.modules.${namespace}.${name} = {
        enable = mkEnabledOption (mdDoc name);
        functional.enable = mkEnabledOption (mdDoc "build123d CAD and Loupe review MCP servers for functional parts");
        organic.enable = mkEnableOption (mdDoc "a local ComfyUI (Hunyuan3D) container and its MCP server for organic models");
      };

      config = mkIf cfg.enable (mkMerge [
        (mkIf homeManagerLoaded {
          home-manager.sharedModules = [
            {
              modules.programs.ai.mcps =
                optionalAttrs cfg.functional.enable functionalMcps
                // optionalAttrs cfg.organic.enable organicMcps;
            }
          ];
        })
        (mkIf cfg.organic.enable {
          assertions = [
            {
              assertion = config.hardware.nvidia-container-toolkit.enable;
              message = "modules.features.print3d.organic needs hardware.nvidia-container-toolkit for the GPU.";
            }
          ];

          virtualisation.oci-containers.containers.comfyui = {
            image = "docker.io/yanwk/comfyui-boot:cu130-slim-v2";
            ports = ["127.0.0.1:${toString comfyPort}:8188"];
            volumes = map (v: "${v}${idmap config}") [
              "comfyui-models:/root/ComfyUI/models"
              "comfyui-hf-hub:/root/.cache/huggingface/hub"
              "comfyui-input:/root/ComfyUI/input"
              "comfyui-output:/root/ComfyUI/output"
              "comfyui-user:/root/ComfyUI/user"
            ];
            extraOptions = ["--device=nvidia.com/gpu=all"];
          };
        })
      ]);
    };
}
