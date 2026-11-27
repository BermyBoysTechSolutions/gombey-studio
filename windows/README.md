# Gombey Studio for Windows (preview)

This is a small Windows desktop client for text-to-image generation with Z-Image Turbo. It uses `stable-diffusion.cpp` as its local inference runtime and is separate from the SwiftUI/MFLUX Mac app. The app stores its settings under `%LOCALAPPDATA%\GombeyStudio` and does not bundle the runtime or model weights.

## Dell setup for a 4 GB NVIDIA GPU

The low-VRAM setup below follows the [stable-diffusion.cpp 4 GB Z-Image guide](https://github.com/leejet/stable-diffusion.cpp/wiki/How-to-Use-Z%E2%80%90Image-on-a-GPU-with-Only-4GB-VRAM). Keep the weights on the external SSD if possible. Start at 512 × 512 and raise the dimensions only after a successful generation. The Q3 diffusion quantization is the safer first try for a 4 GB card.

1. Download a current Windows CUDA build of [`stable-diffusion.cpp`](https://github.com/leejet/stable-diffusion.cpp/releases/latest). Extract the full archive into a folder such as `D:\GombeyStudio\Image-Gen\runtime`; keep its DLL files beside `sd-cli.exe`.
2. Download these three model files into `D:\GombeyStudio\Image-Gen\models`:
   - [Z-Image Turbo Q3_K GGUF (3.14 GB)](https://huggingface.co/leejet/Z-Image-Turbo-GGUF/resolve/main/z_image_turbo-Q3_K.gguf)
   - [Qwen3 4B Q4_K_M text encoder (about 2.5 GB)](https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF/resolve/main/Qwen3-4B-Instruct-2507-Q4_K_M.gguf)
   - [Z-Image VAE](https://huggingface.co/Comfy-Org/z_image_turbo/resolve/main/split_files/vae/ae.safetensors)
3. Download the packaged app from the latest [Build Windows preview workflow](https://github.com/BermyBoysTechSolutions/gombey-studio/actions/workflows/windows-preview.yml): open the newest successful run and download the `Gombey-Studio-Windows-preview` artifact. Extract it, then launch `GombeyStudio.Windows.exe`.
4. Browse to the four files if the defaults do not match your folders, enter a prompt, and generate. The app passes CPU offloading and automatic Flash Attention to `sd-cli.exe` for the low-VRAM configuration.

To build from source, install the [.NET 8 SDK](https://dotnet.microsoft.com/download/dotnet/8.0) and run from PowerShell in the cloned repository:

   ```powershell
   .\windows\GombeyStudio.Windows\Build-Windows.ps1
   ```

The first run loads the model and may take a while. This preview currently supports text-to-image only. It saves PNG images and a JSON settings sidecar to the chosen output folder. Model license terms are set by their publishers; review them before use or redistribution.

## Build manually

The Windows app targets .NET 8 WPF and has no NuGet package dependencies:

```powershell
dotnet publish .\windows\GombeyStudio.Windows\GombeyStudio.Windows.csproj `
  --configuration Release `
  --runtime win-x64 `
  --self-contained true `
  -p:PublishSingleFile=true `
  -p:IncludeNativeLibrariesForSelfExtract=true `
  --output .\artifacts\windows
```
