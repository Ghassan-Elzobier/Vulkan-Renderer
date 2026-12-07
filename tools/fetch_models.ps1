# Downloads the two large test models into models\ (git ignores that folder):
#   models\sponza.obj                     Crytek Sponza, 262,267 triangles
#   models\dragon_recon\dragon_vrip.ply   the Stanford Dragon, 871,414 triangles
# Run it from the repository root. Windows blocks scripts by default, so start it like this:
#   powershell -ExecutionPolicy Bypass -File tools\fetch_models.ps1
# Files already downloaded are skipped. See docs/models.md for where the models come from.

$ErrorActionPreference = 'Stop'
# PowerShell 5 redraws its progress bar for every block it receives, which makes downloads crawl.
$ProgressPreference = 'SilentlyContinue'

New-Item -ItemType Directory -Force -Path models | Out-Null

if (-not (Test-Path models\sponza.obj)) {
    Write-Host 'Downloading Crytek Sponza...'
    Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/jimmiebergmann/Sponza/master/sponza.obj' -OutFile models\sponza.obj
}

if (-not (Test-Path models\dragon_recon\dragon_vrip.ply)) {
    Write-Host 'Downloading the Stanford Dragon...'
    Invoke-WebRequest -Uri 'https://graphics.stanford.edu/pub/3Dscanrep/dragon/dragon_recon.tar.gz' -OutFile models\dragon_recon.tar.gz
    # tar ships with Windows 10 and later.
    tar -xzf models\dragon_recon.tar.gz -C models
    Remove-Item models\dragon_recon.tar.gz
}

Write-Host 'Done: models\sponza.obj and models\dragon_recon\dragon_vrip.ply'
