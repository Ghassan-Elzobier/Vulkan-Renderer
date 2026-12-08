# Vulkan path tracer with a GPU BVH

A path tracer written from scratch in C++20 and Vulkan 1.3 compute shaders (GLSL). Triangle meshes are sorted into a bounding volume hierarchy (BVH), built on the CPU with the binned surface area heuristic (SAH) and traversed on the GPU. With the BVH, scenes of hundreds of thousands of triangles render in milliseconds per frame instead of seconds.

<p>
  <img src="reference/sponza_rx5700xt.png" width="49%" alt="Crytek Sponza, path traced from inside the atrium">
  <img src="reference/dragon_rx5700xt.png" width="49%" alt="The Stanford Dragon, path traced on a ground plane">
</p>

Crytek Sponza (262,267 triangles) and the Stanford Dragon (871,414 triangles) at 1,024 samples per pixel on an RX 5700 XT. Every surface is matte grey and the sky is the only light.

## Results

Millions of paths per second at 800x600, one sample per pixel and at most 8 bounces. Each number comes from the average GPU time of the trace dispatch over 1,000 frames, after 100 warm-up frames, measured with GPU timestamp queries in the windowless harness. One script per platform reruns every number on this page ([docs/benchmark.md](docs/benchmark.md#every-number-in-the-readme)).

| Scene | Triangles | RX 5700 XT, brute force | RX 5700 XT, BVH | Iris Xe, brute force | Iris Xe, BVH |
|---|---:|---:|---:|---:|---:|
| Built-in triangles | 414 | 88.8 | 429 | 7.17 | 60.2 |
| Crytek Sponza | 262,267 | too slow ¹ | 13.0 | too slow ¹ | 1.55 |
| Stanford Dragon | 871,414 | too slow ¹ | 158 | too slow ¹ | 31.4 |

¹ Brute force tests every ray against every triangle. Scaling the built-in scene's brute-force time by the triangle count, one frame would take roughly 3 s for Sponza and 11 s for the dragon on the RX 5700 XT, and 40 s and 140 s on the Iris Xe. Windows resets the GPU driver after 2 s (TDR).

On the built-in scene, the tree makes tracing 4.8 times faster than brute force on the RX 5700 XT and 8.4 times faster on the Iris Xe. With the tree, the dragon has 2,100 times as many triangles as the built-in scene, yet its paths trace only 2.7 times slower on the RX 5700 XT and 1.9 times slower on the Iris Xe.

Building the BVH on the desktop's CPU (one thread), measured with `Bvh_Check`:

| Scene | Build time | Nodes | Depth | SAH cost ² |
|---|---:|---:|---:|---:|
| Crytek Sponza | 0.60 s | 272,777 | 30 | 78.0 |
| Stanford Dragon | 1.99 s | 987,385 | 27 | 50.2 |

² The estimated cost of tracing a random ray through the tree, counting each node visited and each triangle tested as 1. Brute force on Sponza would cost 262,267.

`Bvh_Check` also fires 1,000 random rays through each tree and through brute force on the CPU. Every ray gets the same hit both ways, and the tree finds them about 5,800 times faster on Sponza and 20,000 times faster on the dragon.

## How it works

**Path tracing.** One compute shader invocation traces one pixel. Its ray bounces up to 8 times off matte (Lambertian) or metal surfaces and picks up the sky's colour if it escapes. Each frame adds one sample per pixel to a floating-point accumulation image, so the picture sharpens over time. Random numbers come from a PCG hash of the pixel and frame number, so the same GPU always renders the same image bit for bit.

**Building the BVH (CPU).** The build splits the triangles in two over and over. For each node and each axis, it drops the triangles into 16 bins by centroid, keeping a count and a box per bin. Running totals from both ends then give the left and right side of all 15 planes between the bins, without reading the triangles again. The build keeps the cheapest of the 45 planes by SAH cost, or makes a leaf when splitting would cost more than testing the node's triangles directly. Nodes are 32 bytes: a box, plus one index that points either at the node's two children (stored side by side) or at its first triangle. The triangles are reordered so that each leaf's triangles sit next to each other in memory.

**Traversing the BVH (GPU).** GLSL has no recursion, so each invocation walks the tree with a small fixed-size stack of nodes still to open. It pops a node. At a leaf it tests the leaf's few triangles. At an inner node it tests both children's boxes with the slab test and pushes the ones the ray hits, pushing the nearer one last so that it's opened first. A box that starts beyond the closest triangle found so far is never pushed. That's why opening the near side first pays off: an early close hit makes whole far subtrees drop out.

**Checking it.** `Bvh_Check` fires random rays through the CPU BVH and through brute force and requires the same hit for every ray, including on Sponza. Every GPU change is compared with reference images by RMSE (`Image_Compare`). The GPU traversal draws the built-in triangles scene the way brute force does: at 800x600 and 1,024 samples per pixel the two images differ by RMSE 0.0019 on the RX 5700 XT (5 of the 480,000 pixels off by 1 step in 255), 0.0008 on the Iris Xe (1 pixel) and 0.0017 on lavapipe (4 pixels). The thresholds and measured values are in [reference/README.md](reference/README.md).

## Building and running

Windows, from the repository root:

```powershell
cmake -B build
cmake --build build --config Release
powershell -ExecutionPolicy Bypass -File tools\fetch_models.ps1
.\build\Release\Ray_Tracing_Harness.exe --model models\sponza.obj --inside --out sponza.png
```

- [docs/benchmark.md](docs/benchmark.md) covers prerequisites, Linux, reading the output, getting consistent numbers and the scripts that rerun the numbers above.
- [docs/models.md](docs/models.md) covers the large models, where they come from and the harness options for them.

## Hardware

| GPU | Machine | Driver report |
|---|---|---|
| AMD Radeon RX 5700 XT | Desktop, Windows | [docs/hardware/vulkaninfo-rx5700xt.txt](docs/hardware/vulkaninfo-rx5700xt.txt) |
| Intel Iris Xe | Laptop, Linux | [docs/hardware/vulkaninfo-iris-xe.txt](docs/hardware/vulkaninfo-iris-xe.txt) |

Neither GPU has hardware ray tracing, so the traversal runs as ordinary compute shader code.

## Code layout

| Folder | What it holds |
|---|---|
| `shaders/` | `raytrace.comp`, the path tracer |
| `src/scene/` | Plain C++ with no Vulkan: meshes, OBJ and PLY loading, the BVH build and a CPU traversal |
| `src/vk/` | Vulkan setup: instance and device, swapchain, buffers and images, pipeline |
| `src/render/` | Recording a frame, and uploading a scene into storage buffers |
| `src/bench/` | GPU timestamp timing |
| `src/harness/` | The windowless harness used for every benchmark and reference image |
| `tools/` | `Bvh_Check`, `Image_Compare`, the benchmark scripts and the model download scripts |

## Next

- Build the BVH on the GPU: a linear BVH from Morton codes, with a radix sort in a compute shader.
- Wavefront path tracing, to cut divergence between rays that bounce differently.
- Gaussian splatting.

## Credits

Crytek Sponza by Frank Meinl at Crytek, from [jimmiebergmann/Sponza](https://github.com/jimmiebergmann/Sponza). The Stanford Dragon is from the [Stanford 3D Scanning Repository](https://graphics.stanford.edu/data/3Dscanrep/). The project uses [GLFW](https://www.glfw.org/) and [stb](https://github.com/nothings/stb).
