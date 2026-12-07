# Large test models

Two classic scenes for testing a BVH. They are too big to keep in git, so a script downloads them into `models/`, which git ignores.

| Model | Triangles | File | From |
|---|---|---|---|
| Crytek Sponza | 262,267 | `models/sponza.obj` | Original model by Frank Meinl at Crytek. This repaired OBJ comes from [jimmiebergmann/Sponza](https://github.com/jimmiebergmann/Sponza); its README links the copyright notice. |
| Stanford Dragon | 871,414 | `models/dragon_recon/dragon_vrip.ply` | Stanford Computer Graphics Laboratory, [Stanford 3D Scanning Repository](https://graphics.stanford.edu/data/3Dscanrep/). |

## Downloading them

Run from the repository root.

```powershell
powershell -ExecutionPolicy Bypass -File tools\fetch_models.ps1
```

```bash
sh tools/fetch_models.sh
```

Windows blocks `.ps1` scripts by default, which is why the first command starts PowerShell with `-ExecutionPolicy Bypass`. Both scripts skip files that are already downloaded.

## Rendering them

These scenes need the GPU BVH traversal, which the harness uses by default. `--brute-force` switches it off and tests every ray against every triangle, which is only for small scenes. On lavapipe in the cloud, two brute-force samples of an 80x60 Sponza image took 16 seconds. On Windows, a single dispatch that runs for more than about 2 seconds makes the driver reset the GPU (TDR).

```powershell
.\build\Release\Ray_Tracing_Harness.exe --model models\sponza.obj --inside --out sponza.png
.\build\Release\Ray_Tracing_Harness.exe --model models\dragon_recon\dragon_vrip.ply --out dragon.png
```

- `--model` loads `.obj` or `.ply` files. The PLY loader reads ASCII and binary little-endian files and skips properties it doesn't need, so the Stanford files load as they are. `--obj` is the old name for `--model` and still works.
- Without `--inside`, the model stands on the ground in front of the camera and is 2.4 units long. That suits the dragon.
- `--inside` puts the camera inside the model, which suits buildings. The model is turned so its long side runs away from the camera and scaled to 30 units long. The camera stands on the centre line, a fifth of the length behind the middle and a fifth of the way up. These numbers were tuned on Sponza and give the classic view down the atrium.
- Every model is matte grey (albedo 0.7), because the files' materials and textures aren't read. The only light is the sky, so Sponza is lit through its open roof and its arcades stay dim.

## Checking the BVH on them

`Bvh_Check --model models\sponza.obj` builds the tree, fires random rays and compares the BVH's hits with brute force. In the cloud on Sponza, 5,000 rays gave 0 mismatches. The tree took 0.28 s to build, with SAH cost 78 and depth 30, and the CPU traversal was 4,141 times faster than brute force.
