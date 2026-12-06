#!/bin/sh
# Downloads the two large test models into models/ (git ignores that folder):
#   models/sponza.obj                     Crytek Sponza, 262,267 triangles
#   models/dragon_recon/dragon_vrip.ply   the Stanford Dragon, 871,414 triangles
# Run it from the repository root: sh tools/fetch_models.sh
# Files already downloaded are skipped. See docs/models.md for where the models come from.
set -e
mkdir -p models

if [ ! -f models/sponza.obj ]; then
    echo "Downloading Crytek Sponza..."
    curl -fL -o models/sponza.obj https://raw.githubusercontent.com/jimmiebergmann/Sponza/master/sponza.obj
fi

if [ ! -f models/dragon_recon/dragon_vrip.ply ]; then
    echo "Downloading the Stanford Dragon..."
    curl -fL -o models/dragon_recon.tar.gz https://graphics.stanford.edu/pub/3Dscanrep/dragon/dragon_recon.tar.gz
    tar -xzf models/dragon_recon.tar.gz -C models
    rm models/dragon_recon.tar.gz
fi

echo "Done: models/sponza.obj and models/dragon_recon/dragon_vrip.ply"
