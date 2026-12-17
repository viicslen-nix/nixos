# print3d

MCP servers that let agents make 3D-printable models, plus the GPU service the
organic half needs. Everything is free and local: the paid generators (Meshy,
Tripo) only open their APIs on paid plans.

## Functional parts

- **build123d-mcp** designs parametric parts in code (build123d/OCP) and
  checks them (`measure`, `analyze_printability`, `export` to STL/STEP).
- **Loupe** reviews STLs independently (watertightness, wall thickness,
  overhangs, contact sheets). Its `slice` tool hardcodes macOS Bambu Studio
  paths and does nothing on Linux.

Neither runs from nixpkgs. nixpkgs has no build123d, cadquery or OCP, so both
servers run through `uv` from PyPI manylinux wheels, which load through nix-ld
(the `desktop` preset's `programs.ld`). VTK renders headless via EGL with no
`DISPLAY` and no Xvfb.

Loupe is fetched as a wheel and put on `PYTHONPATH` instead of being launched
with `uvx loupe-cad`, for two reasons:

- nixpkgs' `mcp` is 2.x and Loupe pins `mcp<2`.
- Under `uvx`, every tool fails with `The project directory … is inside the
  cache directory`. Loupe runs its bundled scripts with `uv run <script>.py`,
  and uvx unpacks those scripts into uv's cache. From a store path they run
  fine.

## Organic models

ComfyUI runs in `yanwk/comfyui-boot`, the only maintained image found. Its
built-in nodes run Hunyuan3D 2.0 and 2mini (shape only, about 5–6 GB VRAM).
No Hunyuan, TripoSR or TRELLIS server image is maintained. Hunyuan3D 2.1
needs 10 GB. Tencent's licence does not cover the EU, UK or South Korea.

ComfyUI also runs a text-to-image checkpoint first in the same graph and
unloads it before the 3D stage, so an 8 GB card never holds both models.
Comfy-Org's `comfy-mcp` drives it over `COMFYUI_URL`. It wraps `comfy-cli`,
which is not a dependency of `comfy-mcp`, so the launch passes it with
`--with`.

Nothing downloads models. Before the first run, put a Hunyuan3D checkpoint
and a text-to-image checkpoint into the `comfyui-models` volume, for example
with `podman exec comfyui …` as root. `comfy-mcp`'s own model download tools
write to a local ComfyUI workspace, not into the container. Its partner-model
tools spend Comfy credits only after `auth_login` and with `confirm_spend`.

The container uses the CUDA 13 image, which needs an R580 or newer driver.
