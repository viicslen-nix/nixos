{
  flake.modules.nixos.comfyui = {
    inputs,
    lib,
    config,
    ...
  }:
    with lib; let
      inherit (inputs.self.lib.containers) idmap;

      name = "comfyui";
      namespace = "containers";

      cfg = config.modules.${namespace}.${name};
    in {
      options.modules.${namespace}.${name} = {
        enable = mkEnabledOption (mdDoc name);
      };

      config = mkIf cfg.enable {
        assertions = [
          {
            assertion = config.hardware.nvidia-container-toolkit.enable;
            message = "modules.containers.comfyui needs hardware.nvidia-container-toolkit for the GPU.";
          }
        ];

        virtualisation.oci-containers.containers.comfyui = {
          image = "docker.io/yanwk/comfyui-boot:cu130-slim-v2";
          ports = ["127.0.0.1:8188:8188"];
          volumes = map (v: "${v}${idmap config}") [
            "comfyui-models:/root/ComfyUI/models"
            "comfyui-hf-hub:/root/.cache/huggingface/hub"
            "comfyui-input:/root/ComfyUI/input"
            "comfyui-output:/root/ComfyUI/output"
            "comfyui-user:/root/ComfyUI/user"
          ];
          extraOptions = ["--device=nvidia.com/gpu=all"];
          inherit (config.modules.containers.settings) log-driver;
        };
      };
    };
}
