// The scene's GPU copy: its triangles, materials, spheres and BVH nodes in four device-local
// storage buffers, bound at descriptor bindings 2, 3, 4 and 5.
#pragma once

#include "vk/vulkan.h"
#include "vk/resources.h"
#include "scene/mesh.h"
#include "scene/bvh.h"

struct SceneBuffers {
    Buffer triangles;
    Buffer materials;
    Buffer spheres;
    Buffer bvhNodes;
};

// Packs the scene into the shader's layout and uploads it. An empty list still gets one
// zeroed entry, because a descriptor must point at a real buffer even when
// the chosen scene never reads it.
// `bvh` must have been built from scene.triangles (buildBvh reorders them into leaf order),
// so a leaf's leftOrFirst points at the right triangles in the uploaded buffer.
SceneBuffers uploadScene(VkDevice device, VkPhysicalDevice physicalDevice, VkQueue queue,
                         VkCommandPool commandPool, const Scene& scene, const Bvh& bvh);
void destroySceneBuffers(VkDevice device, const SceneBuffers& scene);
