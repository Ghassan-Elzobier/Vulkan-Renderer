#!/bin/sh
# Runs every check and benchmark the README reports on this machine's GPU, and renders the hero
# images. Run it from the repository root after tools/fetch_models.sh:
#   sh tools/bench.sh irisxe
# The first argument names the GPU in file names (rx5700xt, irisxe, lavapipe). Optional second and
# third arguments change the image size (default 800x600) and the images' samples per pixel
# (default 1024), for a quick trial run. It builds Release first. The full output goes to
# bench-<device>.txt and a summary prints at the end. It takes a few minutes.
# tools/bench.ps1 does the same on Windows.
set -u
device=${1:?"usage: sh tools/bench.sh <device> [WIDTHxHEIGHT] [spp]"}
# Work from the repository root, where the harness finds build/raytrace.comp.spv.
cd "$(dirname "$0")/.." || exit 1
size=${2:-800x600}
spp=${3:-1024}
harness=./build/Ray_Tracing_Harness
compare=./build/Image_Compare
bvhcheck=./build/Bvh_Check
sponza=models/sponza.obj
dragon=models/dragon_recon/dragon_vrip.ply
log=bench-$device.txt
summary=bench-$device-summary.txt
output=bench-$device-step.txt
scratch=bench-$device-scratch.png

# Benchmarks need a Release build: Debug turns on the validation layer, which slows every frame.
cmake -B build -DCMAKE_BUILD_TYPE=Release > /dev/null && cmake --build build || { echo "The build failed"; exit 1; }
for f in "$sponza" "$dragon"; do
    [ -f "$f" ] || { echo "Missing $f: run sh tools/fetch_models.sh first"; exit 1; }
done

date=$(date '+%Y-%m-%d %H:%M')
commit=$(git rev-parse --short HEAD 2> /dev/null || echo unknown)
echo "Benchmark on $device, $date, $size, commit $commit" > "$log"
: > "$summary"

# The lines worth keeping in the summary: timings, checks, tree statistics and errors.
keep='^(Dispatch avg|Mpaths/s|PASS|FAIL|Error|Image: )|SAH cost| nodes, |mismatches|MISMATCH'

step() { # step "title" command args...
    title=$1; shift
    echo "== $title"
    printf '\n== %s\n> %s\n' "$title" "$*" >> "$log"
    "$@" > "$output" 2>&1
    code=$?
    cat "$output" >> "$log"
    echo "$title:" >> "$summary"
    grep -E "$keep" "$output" | grep -v scratch | sed 's/^ */  /' >> "$summary"
    [ "$code" -eq 0 ] || echo "  (exit code $code)" >> "$summary"
}

# 1. The BVH must draw what brute force draws, on this GPU.
step "Triangles image, brute force" "$harness" --scene triangles --brute-force --size "$size" --spp "$spp" --skip-timing --out "bench-$device-bruteforce.png"
step "Triangles image, BVH" "$harness" --scene triangles --size "$size" --spp "$spp" --skip-timing --out "bench-$device-bvh.png"
step "BVH image against brute force" "$compare" "bench-$device-bruteforce.png" "bench-$device-bvh.png" --max-rmse 0.1

# 2. Speed: 100 warm-up frames, then 1000 timed frames of 1 sample each.
step "Speed: triangles, brute force" "$harness" --scene triangles --brute-force --size "$size" --spp 1 --out "$scratch"
step "Speed: triangles, BVH" "$harness" --scene triangles --size "$size" --spp 1 --out "$scratch"
step "Speed: Sponza, BVH" "$harness" --model "$sponza" --inside --size "$size" --spp 1 --out "$scratch"
step "Speed: Stanford Dragon, BVH" "$harness" --model "$dragon" --size "$size" --spp 1 --out "$scratch"

# 3. The BVH build on the CPU: time, size, depth and SAH cost, with 1000 rays checked against brute force.
step "BVH build: Sponza" "$bvhcheck" --model "$sponza" --rays 1000
step "BVH build: Stanford Dragon" "$bvhcheck" --model "$dragon" --rays 1000

# 4. The hero images.
step "Image: Sponza" "$harness" --model "$sponza" --inside --size "$size" --spp "$spp" --skip-timing --out "reference/sponza_$device.png"
step "Image: Stanford Dragon" "$harness" --model "$dragon" --size "$size" --spp "$spp" --skip-timing --out "reference/dragon_$device.png"

gpu=$(grep -m 1 '^GPU: ' "$log" | sed 's/, timestampPeriod.*//')
{
    printf '\n== Summary: %s, %s, %s, commit %s\n' "$device" "$size" "$date" "$commit"
    echo "$gpu"
    cat "$summary"
} > "$output"
cat "$output" >> "$log"
cat "$output"
rm -f "$scratch" "$summary" "$output"
echo
echo "Full output: $log. Paste the summary above into the thread."
