# Gombey Studio

Gombey Studio is a native SwiftUI app for running image generation locally on Apple silicon Macs. It launches MFLUX from a local Python environment and reads model weights from disk. The app does not include or download model weights.

An early Windows desktop client for Z-Image Turbo is available in [`windows/`](windows/README.md). It uses `stable-diffusion.cpp` and supports a quantized 4 GB NVIDIA setup. The Windows app is a separate preview; the Mac app and its MFLUX backend remain unchanged.

## Requirements

- Apple silicon Mac running macOS 14 or later
- Xcode with Swift 6 support
- Python 3.11 or later and [uv](https://docs.astral.sh/uv/)
- MFLUX 0.24.0 installed in the data folder described below
- At least one compatible local model; weights are several gigabytes and are downloaded separately

## Build

Open `GombeyStudio.xcodeproj` in Xcode and build the `GombeyStudio` scheme, or run:

```sh
xcodebuild -project GombeyStudio.xcodeproj \
  -scheme GombeyStudio \
  -configuration Release \
  -destination 'platform=macOS' build
```

The app supports macOS 14 and later. It uses local resources only; no cloud API keys or accounts are needed.

## Install the local runtime

The default data root is `~/GombeyStudio/Image-Gen`. This folder holds the MFLUX environment, models, Hugging Face cache, and generated images. Install MFLUX into the expected environment:

```sh
DATA_ROOT="$HOME/GombeyStudio/Image-Gen"
mkdir -p "$DATA_ROOT/models" "$DATA_ROOT/generated"
uv python install 3.13
uv venv --python 3.13 "$DATA_ROOT/mflux-env"
uv pip install --python "$DATA_ROOT/mflux-env/bin/python" 'mflux==0.24.0' 'huggingface_hub[hf_xet]'
```

To keep large model files on an external drive, create `~/GombeyStudio/Image-Gen` as a symlink to a folder on that drive. The app uses the same data-root structure either way.

## Download model weights

The first model in the registry is Z-Image Turbo. Download its MFLUX quantization to the path already set in the registry:

```sh
DATA_ROOT="$HOME/GombeyStudio/Image-Gen"
"$DATA_ROOT/mflux-env/bin/hf" download filipstrand/Z-Image-Turbo-mflux-4bit \
  --local-dir "$DATA_ROOT/models/z-image-turbo-4bit"
```

The optional Qwen model and LoRA can be downloaded separately. Review and accept their terms on Hugging Face before downloading. The Qwen Research License limits use to non-commercial research and evaluation; the LoRA inherits that license. Do not redistribute those weights as part of this project.

```sh
DATA_ROOT="$HOME/GombeyStudio/Image-Gen"
"$DATA_ROOT/mflux-env/bin/hf" download mflux-community/qwen-image-2-1-turbo-mflux-q4 \
  --local-dir "$DATA_ROOT/models/qwen-image-2-1-turbo-mflux-q4"
mkdir -p "$DATA_ROOT/models/qwen-image-2-1-turbo-mflux-q4/lora"
"$DATA_ROOT/mflux-env/bin/hf" download JoyFusionAI/Qwen-Image-2.1-Uncensored-LoRA \
  qwen-image-2.1-uncensored-lora.safetensors \
  --local-dir "$DATA_ROOT/models/qwen-image-2-1-turbo-mflux-q4/lora"
```

Model weights and the local MFLUX runtime are not included in the source repository. Read each model's own card and license before use: [Z-Image MFLUX quantization](https://huggingface.co/filipstrand/Z-Image-Turbo-mflux-4bit), [Qwen MFLUX Q4](https://huggingface.co/mflux-community/qwen-image-2-1-turbo-mflux-q4), and [Qwen uncensored LoRA](https://huggingface.co/JoyFusionAI/Qwen-Image-2.1-Uncensored-LoRA).

## Configure and run

On first launch, the app copies a default model registry to `~/Library/Application Support/com.gombeytech.GombeyStudio/models.json`. The registry uses paths under `~/GombeyStudio/Image-Gen`; `~` is expanded by the app. Use **Edit registry**, then **Refresh**, after changing model paths or adding another compatible model.

Z-Image Turbo defaults to 768 × 768 and 9 steps. Qwen Turbo defaults to 768 × 768 and 8 steps. Both use seed 42 and MFLUX low-memory mode. On a 16 GB Mac Mini, one local 512 × 512 Qwen generation took about 14 minutes; speed varies by Mac and settings.

Inference runs offline once the runtime and weights are present. The app writes generated PNGs and JSON sidecars to the selected output folder. It runs one generation at a time, and Cancel stops only its MFLUX child process.

Both Turbo adapters support image-to-image. Neither uses negative prompts with Turbo guidance, so the app disables that field. Image-to-image strength adjusts the starting image and does not guarantee identity preservation.

## License and assets

Gombey Studio's source code and build configuration are licensed under MIT; see [`LICENSE`](LICENSE). That license does not cover the Gombey Tech name, logo, or app artwork, which remain Gombey Tech property. The bundled Inter and Outfit fonts use the SIL Open Font License; their license notices are in `Resources`. Model weights and MFLUX are separate works under their own licenses.

This repository contains source code, not a signed installer. A build from this project is not configured for Mac App Store distribution or notarized release.
