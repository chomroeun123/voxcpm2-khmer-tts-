<#
.SYNOPSIS
    Install VoxCPM2 Khmer TTS locally in an isolated Python 3.11 environment.
.DESCRIPTION
    Sets up uv + Python 3.11 + PyTorch + VoxCPM2 without touching system Python.
#>
param(
    [string]$InstallDir = "$env:USERPROFILE\voxcpm2-khmer",
    [string]$ModelId = "openbmb/VoxCPM2",
    [switch]$CpuOnly,
    [switch]$DownloadModel
)

$ErrorActionPreference = "Stop"

Write-Host "=== VoxCPM2 Khmer TTS Local Installer ===" -ForegroundColor Cyan
Write-Host "Install directory: $InstallDir"

# 1. Ensure uv is available (handles Python 3.11 cleanly even if system Python is 3.15+)
if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
    Write-Host "[1/5] Installing uv package manager..." -ForegroundColor Yellow
    powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"
    $env:Path = "$env:USERPROFILE\.local\bin;$env:USERPROFILE\.cargo\bin;$env:Path"
    if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
        throw "uv installation failed or is not on PATH. Restart PowerShell and retry."
    }
} else {
    Write-Host "[1/5] uv already installed." -ForegroundColor Green
}

# 2. Check GPU VRAM
$useCuda = -not $CpuOnly
if ($useCuda) {
    $gpuInfo = & nvidia-smi --query-gpu=name,memory.total --format=csv,noheader 2>$null
    if ($LASTEXITCODE -eq 0 -and $gpuInfo) {
        Write-Host "[2/5] Detected NVIDIA GPU: $gpuInfo" -ForegroundColor Green
        if ($gpuInfo -match "(\d+)\s*MiB") {
            $vramMb = [int]$Matches[1]
            if ($vramMb -lt 7500) {
                Write-Warning "GPU VRAM is ${vramMb} MiB (< 8 GB). Standard VoxCPM2 BF16/FP16 usually needs ~8 GB VRAM. CUDA PyTorch will still be installed, but use '--device cpu' or see references/low_vram_gguf_guide.md if CUDA runs out of memory."
            }
        }
    } else {
        Write-Warning "[2/5] No NVIDIA GPU detected via nvidia-smi. Switching to CPU PyTorch."
        $useCuda = $false
    }
} else {
    Write-Host "[2/5] CpuOnly flag set. Installing CPU PyTorch." -ForegroundColor Yellow
}

# 3. Create isolated Python 3.11 virtual environment
New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
$venvPath = Join-Path $InstallDir ".venv"
Write-Host "[3/5] Creating Python 3.11 virtual environment at $venvPath..." -ForegroundColor Cyan
uv venv $venvPath --python 3.11 --seed

$pythonExe = Join-Path $venvPath "Scripts\python.exe"

# 4. Install PyTorch + VoxCPM
Write-Host "[4/5] Installing PyTorch and VoxCPM packages..." -ForegroundColor Cyan
if ($useCuda) {
    uv pip install --python $pythonExe torch torchaudio --index-url https://download.pytorch.org/whl/cu124
} else {
    uv pip install --python $pythonExe torch torchaudio
}
uv pip install --python $pythonExe voxcpm soundfile numpy "huggingface_hub[cli]"

# 5. Verify installation & optionally download model
Write-Host "[5/5] Verifying installation..." -ForegroundColor Cyan
& $pythonExe -c "import torch, soundfile; from voxcpm import VoxCPM; print('PyTorch:', torch.__version__, '| CUDA available:', torch.cuda.is_available())"

if ($DownloadModel) {
    Write-Host "Pre-downloading model weights for $ModelId..." -ForegroundColor Cyan
    & $pythonExe -c "from huggingface_hub import snapshot_download; print('Downloaded to:', snapshot_download('$ModelId'))"
}

Write-Host ""
Write-Host "=== Installation Complete ===" -ForegroundColor Green
Write-Host "Python executable: $pythonExe"
Write-Host "To run Khmer TTS: & `"$pythonExe`" `"$PSScriptRoot\khmer_tts.py`" --text `"សួស្តី!`" --output test.wav"
