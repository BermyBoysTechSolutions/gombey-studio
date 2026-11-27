$ErrorActionPreference = "Stop"

$project = Join-Path $PSScriptRoot "GombeyStudio.Windows.csproj"
$output = Join-Path $PSScriptRoot "..\..\artifacts\windows"

dotnet publish $project `
    --configuration Release `
    --runtime win-x64 `
    --self-contained true `
    -p:PublishSingleFile=true `
    -p:IncludeNativeLibrariesForSelfExtract=true `
    --output $output

Write-Host "Windows app published to: $output"
