using System.Diagnostics;
using System.IO;
using System.Text;
using System.Text.Json;
using System.Windows;
using System.Windows.Media.Imaging;
using Microsoft.Win32;

namespace GombeyStudio.Windows;

public partial class MainWindow : Window
{
    private readonly string _settingsPath;
    private CancellationTokenSource? _generationCancellation;

    public MainWindow()
    {
        InitializeComponent();
        _settingsPath = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "GombeyStudio",
            "settings-windows.json");
        RestoreSettings();
        Closing += (_, _) =>
        {
            SaveSettings();
            _generationCancellation?.Cancel();
        };
    }

    private void RestoreSettings()
    {
        try
        {
            if (File.Exists(_settingsPath))
            {
                var saved = JsonSerializer.Deserialize<WindowsSettings>(File.ReadAllText(_settingsPath));
                if (saved is not null)
                {
                    RuntimeBox.Text = saved.RuntimePath;
                    DiffusionModelBox.Text = saved.DiffusionModelPath;
                    TextEncoderBox.Text = saved.TextEncoderPath;
                    VaeBox.Text = saved.VaePath;
                    OutputFolderBox.Text = saved.OutputFolder;
                    PromptBox.Text = saved.Prompt;
                    WidthBox.Text = saved.Width.ToString();
                    HeightBox.Text = saved.Height.ToString();
                    StepsBox.Text = saved.Steps.ToString();
                    SeedBox.Text = saved.Seed.ToString();
                    return;
                }
            }
        }
        catch (Exception ex)
        {
            AppendLog($"Could not load saved settings: {ex.Message}");
        }

        var dataRoot = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "GombeyStudio",
            "Image-Gen");
        RuntimeBox.Text = Path.Combine(dataRoot, "runtime", "sd-cli.exe");
        DiffusionModelBox.Text = Path.Combine(dataRoot, "models", "z_image_turbo-Q3_K.gguf");
        TextEncoderBox.Text = Path.Combine(dataRoot, "models", "Qwen3-4B-Instruct-2507-Q4_K_M.gguf");
        VaeBox.Text = Path.Combine(dataRoot, "models", "ae.safetensors");
        OutputFolderBox.Text = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.MyPictures),
            "Gombey Studio");
    }

    private void SaveSettings()
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(_settingsPath)!);
            var settings = new WindowsSettings
            {
                RuntimePath = RuntimeBox.Text.Trim(),
                DiffusionModelPath = DiffusionModelBox.Text.Trim(),
                TextEncoderPath = TextEncoderBox.Text.Trim(),
                VaePath = VaeBox.Text.Trim(),
                OutputFolder = OutputFolderBox.Text.Trim(),
                Prompt = PromptBox.Text,
                Width = ReadInt(WidthBox, 512),
                Height = ReadInt(HeightBox, 512),
                Steps = ReadInt(StepsBox, 9),
                Seed = ReadInt(SeedBox, 42)
            };
            File.WriteAllText(_settingsPath, JsonSerializer.Serialize(settings, new JsonSerializerOptions { WriteIndented = true }));
        }
        catch (Exception ex)
        {
            AppendLog($"Could not save settings: {ex.Message}");
        }
    }

    private void BrowseRuntime_Click(object sender, RoutedEventArgs e)
    {
        ChooseFile(RuntimeBox, "sd-cli.exe|sd-cli.exe|Executable files|*.exe|All files|*.*");
    }

    private void BrowseDiffusion_Click(object sender, RoutedEventArgs e)
    {
        ChooseFile(DiffusionModelBox, "GGUF model|*.gguf|All files|*.*");
    }

    private void BrowseTextEncoder_Click(object sender, RoutedEventArgs e)
    {
        ChooseFile(TextEncoderBox, "GGUF model|*.gguf|All files|*.*");
    }

    private void BrowseVae_Click(object sender, RoutedEventArgs e)
    {
        ChooseFile(VaeBox, "Safetensors model|*.safetensors|All files|*.*");
    }

    private void ChooseFile(System.Windows.Controls.TextBox target, string filter)
    {
        var dialog = new OpenFileDialog
        {
            Filter = string.Join("|", filter.Split('|').Chunk(2).Select(pair => $"{pair[0]} ({pair[1]})|{pair[1]}")),
            CheckFileExists = true,
            Multiselect = false
        };
        if (dialog.ShowDialog(this) == true)
        {
            target.Text = dialog.FileName;
            SaveSettings();
        }
    }

    private void BrowseOutput_Click(object sender, RoutedEventArgs e)
    {
        var dialog = new OpenFolderDialog
        {
            Title = "Choose where Gombey Studio saves images",
            Multiselect = false,
            FolderName = Directory.Exists(OutputFolderBox.Text) ? OutputFolderBox.Text : ""
        };
        if (dialog.ShowDialog(this) == true)
        {
            OutputFolderBox.Text = dialog.FolderName;
            SaveSettings();
        }
    }

    private async void Generate_Click(object sender, RoutedEventArgs e)
    {
        if (_generationCancellation is not null)
        {
            return;
        }

        try
        {
            ValidateInputs();
            SaveSettings();
            Directory.CreateDirectory(OutputFolderBox.Text.Trim());
            var outputPath = Path.Combine(
                OutputFolderBox.Text.Trim(),
                $"gombey-studio-{DateTime.Now:yyyyMMdd-HHmmss}-{Guid.NewGuid():N}.png");
            var width = ReadInt(WidthBox, 512);
            var height = ReadInt(HeightBox, 512);
            var steps = ReadInt(StepsBox, 9);
            var seed = ReadInt(SeedBox, 42);
            var arguments = new[]
            {
                "--diffusion-model", DiffusionModelBox.Text.Trim(),
                "--vae", VaeBox.Text.Trim(),
                "--llm", TextEncoderBox.Text.Trim(),
                "-p", PromptBox.Text.Trim(),
                "-W", width.ToString(),
                "-H", height.ToString(),
                "--steps", steps.ToString(),
                "--cfg-scale", "1.0",
                "--sampling-method", "euler",
                "--flash-attn", "auto",
                "--offload-to-cpu",
                "-s", seed.ToString(),
                "-o", outputPath
            };

            _generationCancellation = new CancellationTokenSource();
            GenerateButton.IsEnabled = false;
            CancelButton.IsEnabled = true;
            StatusText.Text = "Loading Z-Image Turbo. The first run can take a while on a 4 GB card…";
            LogBox.Clear();
            PreviewImage.Visibility = Visibility.Collapsed;
            PreviewPlaceholder.Visibility = Visibility.Visible;

            await StableDiffusionProcess.RunAsync(
                RuntimeBox.Text.Trim(),
                arguments,
                AppendLog,
                _generationCancellation.Token);

            if (!File.Exists(outputPath))
            {
                throw new InvalidOperationException("The runtime finished without creating an image. Check the log for details.");
            }

            WriteMetadata(outputPath, width, height, steps, seed);
            ShowImage(outputPath);
            StatusText.Text = $"Saved {Path.GetFileName(outputPath)}";
            AppendLog($"Image saved to {outputPath}");
        }
        catch (OperationCanceledException)
        {
            StatusText.Text = "Generation cancelled.";
            AppendLog("Generation cancelled.");
        }
        catch (Exception ex)
        {
            StatusText.Text = "Generation needs attention.";
            AppendLog(ex.Message);
            MessageBox.Show(this, ex.Message, "Gombey Studio", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
        finally
        {
            _generationCancellation?.Dispose();
            _generationCancellation = null;
            GenerateButton.IsEnabled = true;
            CancelButton.IsEnabled = false;
        }
    }

    private void Cancel_Click(object sender, RoutedEventArgs e)
    {
        _generationCancellation?.Cancel();
        StatusText.Text = "Stopping the local generation process…";
    }

    private void OpenOutput_Click(object sender, RoutedEventArgs e)
    {
        var folder = OutputFolderBox.Text.Trim();
        if (Directory.Exists(folder))
        {
            Process.Start(new ProcessStartInfo("explorer.exe", $"\"{folder}\"") { UseShellExecute = true });
        }
        else
        {
            MessageBox.Show(this, "The output folder does not exist yet.", "Gombey Studio", MessageBoxButton.OK, MessageBoxImage.Information);
        }
    }

    private void ValidateInputs()
    {
        var requiredFiles = new[]
        {
            (RuntimeBox.Text.Trim(), "stable-diffusion.cpp runtime (sd-cli.exe)"),
            (DiffusionModelBox.Text.Trim(), "Z-Image Turbo GGUF"),
            (TextEncoderBox.Text.Trim(), "Qwen 3 text encoder GGUF"),
            (VaeBox.Text.Trim(), "VAE")
        };
        foreach (var (path, name) in requiredFiles)
        {
            if (string.IsNullOrWhiteSpace(path) || !File.Exists(path))
            {
                throw new FileNotFoundException($"Choose a valid file for {name}.", path);
            }
        }

        if (string.IsNullOrWhiteSpace(PromptBox.Text))
        {
            throw new InvalidOperationException("Enter an image prompt first.");
        }

        var width = ReadInt(WidthBox, 0);
        var height = ReadInt(HeightBox, 0);
        if (width is < 256 or > 1536 || height is < 256 or > 1536 || width % 16 != 0 || height % 16 != 0)
        {
            throw new InvalidOperationException("Width and height must be 256–1536 pixels and divisible by 16. Start with 512 × 512 on this GPU.");
        }

        var steps = ReadInt(StepsBox, 0);
        if (steps is < 1 or > 50)
        {
            throw new InvalidOperationException("Steps must be between 1 and 50. Z-Image Turbo's default is 9.");
        }

        if (ReadInt(SeedBox, -1) < 0)
        {
            throw new InvalidOperationException("Seed must be a non-negative integer.");
        }

        if (string.IsNullOrWhiteSpace(OutputFolderBox.Text))
        {
            throw new InvalidOperationException("Choose an output folder.");
        }
    }

    private void WriteMetadata(string imagePath, int width, int height, int steps, int seed)
    {
        var metadata = new
        {
            application = "Gombey Studio",
            platform = "Windows",
            generatedAt = DateTimeOffset.Now,
            model = Path.GetFileName(DiffusionModelBox.Text.Trim()),
            backend = "stable-diffusion.cpp",
            prompt = PromptBox.Text.Trim(),
            width,
            height,
            steps,
            seed,
            cpuOffload = true,
            diffusionModel = DiffusionModelBox.Text.Trim(),
            textEncoder = TextEncoderBox.Text.Trim(),
            vae = VaeBox.Text.Trim()
        };
        File.WriteAllText(Path.ChangeExtension(imagePath, ".json"), JsonSerializer.Serialize(metadata, new JsonSerializerOptions { WriteIndented = true }));
    }

    private void ShowImage(string path)
    {
        var image = new BitmapImage();
        image.BeginInit();
        image.CacheOption = BitmapCacheOption.OnLoad;
        image.UriSource = new Uri(path);
        image.EndInit();
        image.Freeze();
        PreviewImage.Source = image;
        PreviewImage.Visibility = Visibility.Visible;
        PreviewPlaceholder.Visibility = Visibility.Collapsed;
    }

    private void AppendLog(string message)
    {
        Dispatcher.Invoke(() =>
        {
            LogBox.AppendText(message + Environment.NewLine);
            if (LogBox.Text.Length > 24_000)
            {
                LogBox.Text = LogBox.Text[^20_000..];
            }
            LogBox.ScrollToEnd();
        });
    }

    private static int ReadInt(System.Windows.Controls.TextBox field, int fallback) =>
        int.TryParse(field.Text, out var value) ? value : fallback;

    private sealed class WindowsSettings
    {
        public string RuntimePath { get; set; } = "";
        public string DiffusionModelPath { get; set; } = "";
        public string TextEncoderPath { get; set; } = "";
        public string VaePath { get; set; } = "";
        public string OutputFolder { get; set; } = "";
        public string Prompt { get; set; } = "";
        public int Width { get; set; } = 512;
        public int Height { get; set; } = 512;
        public int Steps { get; set; } = 9;
        public int Seed { get; set; } = 42;
    }
}

internal static class StableDiffusionProcess
{
    public static async Task RunAsync(
        string executablePath,
        IEnumerable<string> arguments,
        Action<string> onOutput,
        CancellationToken cancellationToken)
    {
        var startInfo = new ProcessStartInfo
        {
            FileName = executablePath,
            WorkingDirectory = Path.GetDirectoryName(executablePath) ?? AppContext.BaseDirectory,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardOutputEncoding = Encoding.UTF8,
            StandardErrorEncoding = Encoding.UTF8
        };
        foreach (var argument in arguments)
        {
            startInfo.ArgumentList.Add(argument);
        }

        using var process = new Process { StartInfo = startInfo };
        if (!process.Start())
        {
            throw new InvalidOperationException("Windows could not start sd-cli.exe.");
        }

        var stdout = DrainAsync(process.StandardOutput, onOutput);
        var stderr = DrainAsync(process.StandardError, onOutput);
        using var registration = cancellationToken.Register(() =>
        {
            try
            {
                if (!process.HasExited)
                {
                    process.Kill(entireProcessTree: true);
                }
            }
            catch (InvalidOperationException)
            {
            }
            catch (System.ComponentModel.Win32Exception)
            {
            }
        });

        await process.WaitForExitAsync();
        await Task.WhenAll(stdout, stderr);
        cancellationToken.ThrowIfCancellationRequested();

        if (process.ExitCode != 0)
        {
            throw new InvalidOperationException($"sd-cli.exe exited with code {process.ExitCode}. Review the runtime output below for the error.");
        }
    }

    private static async Task DrainAsync(StreamReader reader, Action<string> onOutput)
    {
        while (await reader.ReadLineAsync() is { } line)
        {
            onOutput(line);
        }
    }
}
