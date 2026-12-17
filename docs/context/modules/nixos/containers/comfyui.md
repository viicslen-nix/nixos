# comfyui

The GPU service behind the ai flake's `print3d` integration (`organic`), which
points `comfy-mcp` at `127.0.0.1:8188`.

`yanwk/comfyui-boot` is the only maintained ComfyUI image found. Its built-in
nodes run Hunyuan3D 2.0 and 2mini (shape only, about 5–6 GB VRAM). No
Hunyuan, TripoSR or TRELLIS server image is maintained. Hunyuan3D 2.1 needs
10 GB. Tencent's licence does not cover the EU, UK or South Korea.

A workflow runs a text-to-image checkpoint first and unloads it before the 3D
stage, so an 8 GB card never holds both models.

Nothing downloads models. Before the first run, put a Hunyuan3D checkpoint and
a text-to-image checkpoint into the `comfyui-models` volume, for example with
`podman exec comfyui …` as root.

The image is the CUDA 13 build, which needs an R580 or newer driver.
