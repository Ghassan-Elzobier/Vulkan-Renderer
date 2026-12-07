# Runs every check and benchmark the README reports on this machine's GPU, and renders the hero
# images. Run it from the repository root after tools\fetch_models.ps1. Windows blocks scripts by
# default, so start it like this:
#   powershell -ExecutionPolicy Bypass -File tools\bench.ps1 -Device rx5700xt
# -Device names the GPU in file names (rx5700xt, irisxe). -Size and -Spp change the image size
# (default 800x600) and the images' samples per pixel (default 1024), for a quick trial run:
#   powershell -ExecutionPolicy Bypass -File tools\bench.ps1 -Device rx5700xt -Size 200x150 -Spp 16
# It builds Release first. The full output goes to bench-<device>.txt and a summary prints at the
# end. It takes a few minutes. tools/bench.sh does the same on Linux.

param(
    [Parameter(Mandatory = $true)][string]$Device,
    [string]$Size = '800x600',
    [int]$Spp = 1024
)

# Keep going when a step fails, so one failure doesn't hide the other results.
$ErrorActionPreference = 'Continue'
# Work from the repository root, where the harness finds build\raytrace.comp.spv.
Set-Location (Split-Path -Parent $PSScriptRoot)

$harness = '.\build\Release\Ray_Tracing_Harness.exe'
$compare = '.\build\Release\Image_Compare.exe'
$bvhCheck = '.\build\Release\Bvh_Check.exe'
$sponza = 'models\sponza.obj'
$dragon = 'models\dragon_recon\dragon_vrip.ply'
$log = "bench-$Device.txt"
$scratch = "bench-$Device-scratch.png"

# Benchmarks need a Release build: Debug turns on the validation layer, which slows every frame.
if (-not (Test-Path build\CMakeCache.txt)) { cmake -B build }
cmake --build build --config Release
if ($LASTEXITCODE -ne 0) { Write-Host 'The build failed'; exit 1 }
foreach ($f in @($harness, $compare, $bvhCheck)) {
    if (-not (Test-Path $f)) { Write-Host "Missing ${f} after the build"; exit 1 }
}
foreach ($f in @($sponza, $dragon)) {
    if (-not (Test-Path $f)) {
        Write-Host "Missing ${f}: run powershell -ExecutionPolicy Bypass -File tools\fetch_models.ps1 first"
        exit 1
    }
}

$date = Get-Date -Format 'yyyy-MM-dd HH:mm'
$commit = $null
try { $commit = git rev-parse --short HEAD } catch { }
if (-not $commit) { $commit = 'unknown' }
Set-Content -Path $log -Encoding UTF8 -Value "Benchmark on $Device, $date, $Size, commit $commit"
$summary = New-Object System.Collections.Generic.List[string]

# The lines worth keeping in the summary: timings, checks, tree statistics and errors.
$keep = '^(Dispatch avg|Mpaths/s|PASS|FAIL|Error|Image: )|SAH cost| nodes, |mismatches|MISMATCH'

# Runs one program, adds everything it prints to the log and its key lines to the summary.
function Step([string]$Title, [string]$Exe, [string[]]$Arguments) {
    Write-Host "== $Title"
    Add-Content -Path $log -Encoding UTF8 -Value @('', "== $Title", "> $Exe $($Arguments -join ' ')")
    # 2>&1 turns each line a program writes to stderr into an error record; "$_" turns it back
    # into the line it wrote.
    $lines = @(& $Exe @Arguments 2>&1 | ForEach-Object { "$_" })
    $code = $LASTEXITCODE
    if ($lines.Count -gt 0) { Add-Content -Path $log -Encoding UTF8 -Value $lines }
    $summary.Add("${Title}:")
    foreach ($line in $lines) {
        if ($line -cmatch $keep -and $line -notmatch 'scratch') { $summary.Add('  ' + $line.Trim()) }
    }
    if ($code -ne 0) { $summary.Add("  (exit code $code)") }
}

# 1. The BVH must draw what brute force draws, on this GPU.
Step 'Triangles image, brute force' $harness @('--scene', 'triangles', '--brute-force', '--size', $Size, '--spp', $Spp, '--skip-timing', '--out', "bench-$Device-bruteforce.png")
Step 'Triangles image, BVH' $harness @('--scene', 'triangles', '--size', $Size, '--spp', $Spp, '--skip-timing', '--out', "bench-$Device-bvh.png")
Step 'BVH image against brute force' $compare @("bench-$Device-bruteforce.png", "bench-$Device-bvh.png", '--max-rmse', '0.1')

# 2. Speed: 100 warm-up frames, then 1000 timed frames of 1 sample each.
Step 'Speed: triangles, brute force' $harness @('--scene', 'triangles', '--brute-force', '--size', $Size, '--spp', '1', '--out', $scratch)
Step 'Speed: triangles, BVH' $harness @('--scene', 'triangles', '--size', $Size, '--spp', '1', '--out', $scratch)
Step 'Speed: Sponza, BVH' $harness @('--model', $sponza, '--inside', '--size', $Size, '--spp', '1', '--out', $scratch)
Step 'Speed: Stanford Dragon, BVH' $harness @('--model', $dragon, '--size', $Size, '--spp', '1', '--out', $scratch)

# 3. The BVH build on the CPU: time, size, depth and SAH cost, with 1000 rays checked against brute force.
Step 'BVH build: Sponza' $bvhCheck @('--model', $sponza, '--rays', '1000')
Step 'BVH build: Stanford Dragon' $bvhCheck @('--model', $dragon, '--rays', '1000')

# 4. The hero images.
Step 'Image: Sponza' $harness @('--model', $sponza, '--inside', '--size', $Size, '--spp', $Spp, '--skip-timing', '--out', "reference\sponza_$Device.png")
Step 'Image: Stanford Dragon' $harness @('--model', $dragon, '--size', $Size, '--spp', $Spp, '--skip-timing', '--out', "reference\dragon_$Device.png")

$gpu = Select-String -Path $log -Pattern '^GPU: ' | Select-Object -First 1 | ForEach-Object { $_.Line -replace ', timestampPeriod.*', '' }
$report = @('', "== Summary: $Device, $Size, $date, commit $commit", "$gpu") + $summary.ToArray()
Add-Content -Path $log -Encoding UTF8 -Value $report
$report | ForEach-Object { Write-Host $_ }
Remove-Item -Path $scratch -ErrorAction SilentlyContinue
Write-Host ''
Write-Host "Full output: $log. Paste the summary above into the thread."
