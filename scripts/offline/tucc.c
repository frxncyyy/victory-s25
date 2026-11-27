/* tucc: compile one SPIR-V module through Turnip (host build + freedreno
 * drm-shim) the way a pipeline creation on the phone would, and print
 *   RESULT <VkResult number> <stage>
 * on stdout. Turnip's own stderr (vtn errors, the victory-s25
 * "retrying with unstructured CFG" lines) is left on stderr for the caller.
 *
 * Descriptor set layouts / push constants are reflected from the module so
 * that every (set, binding) the SPIR-V uses exists in the pipeline layout.
 * Graphics stages are compiled as VK_EXT_graphics_pipeline_library pieces
 * (pre-rasterization for VS/mesh, fragment-shader library for FS): Turnip
 * compiles their shaders (spirv_to_nir + tu lowering + ir3) at library
 * creation, without needing the partner stages.
 *
 * build: gcc -O2 -o tucc tucc.c -lvulkan
 * run:   VK_DRIVER_FILES=<build>/src/freedreno/vulkan/freedreno_devenv_icd.x86_64.json \
 *        LD_PRELOAD=<build>/src/freedreno/drm-shim/libfreedreno_noop_drm_shim.so \
 *        FD_CHIP_ID=44050001 MESA_SHADER_CACHE_DISABLE=true ./tucc file.spv
 */
#include <vulkan/vulkan.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>

#define MAXID (1u << 22)
#define MAXB 256

static uint32_t *W; static size_t NW;
static uint32_t *def;          /* id -> word index of defining instruction */
static uint32_t *dset, *dbind; /* id -> set+1, binding+1 */
static uint8_t *blk;           /* id -> 1 Block, 2 BufferBlock */

struct binding { uint32_t set, binding, count; int ntypes; VkDescriptorType types[6]; };
static struct binding B[MAXB]; static int NB;

static void add_binding(uint32_t set, uint32_t b, VkDescriptorType t, uint32_t count)
{
   for (int i = 0; i < NB; i++) {
      if (B[i].set == set && B[i].binding == b) {
         if (count > B[i].count) B[i].count = count;
         for (int j = 0; j < B[i].ntypes; j++) if (B[i].types[j] == t) return;
         if (B[i].ntypes < 6) B[i].types[B[i].ntypes++] = t;
         return;
      }
   }
   if (NB == MAXB) return;
   B[NB].set = set; B[NB].binding = b; B[NB].count = count; B[NB].ntypes = 1; B[NB].types[0] = t; NB++;
}

static VKAPI_ATTR VkBool32 VKAPI_CALL
dbg_cb(VkDebugUtilsMessageSeverityFlagBitsEXT sev, VkDebugUtilsMessageTypeFlagsEXT type,
       const VkDebugUtilsMessengerCallbackDataEXT *d, void *u)
{
   (void)type; (void)u;
   if (sev >= VK_DEBUG_UTILS_MESSAGE_SEVERITY_WARNING_BIT_EXT)
      fprintf(stderr, "VKLOG %s: %s\n", sev >= VK_DEBUG_UTILS_MESSAGE_SEVERITY_ERROR_BIT_EXT ? "error" : "warning",
              d->pMessage ? d->pMessage : "");
   return VK_FALSE;
}

static uint32_t op(uint32_t id) { return def[id] ? (W[def[id]] & 0xffff) : 0; }
static uint32_t opnd(uint32_t id, int k) { return W[def[id] + k]; }

int main(int argc, char **argv)
{
   if (argc < 2) { fprintf(stderr, "usage: tucc file.spv\n"); return 2; }
   FILE *f = fopen(argv[1], "rb");
   if (!f) { perror(argv[1]); return 2; }
   fseek(f, 0, SEEK_END); long sz = ftell(f); fseek(f, 0, SEEK_SET);
   W = malloc(sz + 4);
   if (fread(W, 1, sz, f) != (size_t)sz) { fprintf(stderr, "read error\n"); return 2; }
   fclose(f);
   NW = sz / 4;
   if (NW < 5 || W[0] != 0x07230203) { printf("RESULT bad-spirv -\n"); return 3; }
   uint32_t bound = W[3];
   if (bound > MAXID) { printf("RESULT bad-spirv -\n"); return 3; }
   def = calloc(bound + 1, 4); dset = calloc(bound + 1, 4); dbind = calloc(bound + 1, 4); blk = calloc(bound + 1, 1);

   int exec_model = -1; char entry[256] = "main";
   uint32_t push_size = 0;
   /* pass 1: definitions + decorations */
   for (size_t i = 5; i < NW;) {
      uint32_t o = W[i] & 0xffff, len = W[i] >> 16;
      if (!len || i + len > NW) break;
      switch (o) {
      case 15: /* OpEntryPoint */
         if (exec_model < 0) { exec_model = W[i + 1]; snprintf(entry, sizeof(entry), "%s", (const char *)&W[i + 3]); }
         break;
      case 71: /* OpDecorate */
         if (W[i + 1] < bound) {
            if (W[i + 2] == 34) dset[W[i + 1]] = W[i + 3] + 1;
            else if (W[i + 2] == 33) dbind[W[i + 1]] = W[i + 3] + 1;
            else if (W[i + 2] == 2) blk[W[i + 1]] = 1;
            else if (W[i + 2] == 3) blk[W[i + 1]] = 2;
         }
         break;
      /* types with result id in word 1 */
      case 19: case 20: case 21: case 22: case 23: case 24: case 25: case 26: case 27: case 28:
      case 29: case 30: case 32: case 5341: case 4472:
         if (W[i + 1] < bound) def[W[i + 1]] = i;
         break;
      case 43: case 59: /* OpConstant, OpVariable: result id in word 2 */
         if (W[i + 2] < bound) def[W[i + 2]] = i;
         break;
      }
      i += len;
   }
   /* pass 2: variables */
   for (size_t i = 5; i < NW;) {
      uint32_t o = W[i] & 0xffff, len = W[i] >> 16;
      if (!len || i + len > NW) break;
      if (o == 59) {
         uint32_t ptype = W[i + 1], id = W[i + 2], sc = W[i + 3];
         if (op(ptype) != 32) goto next;
         uint32_t t = opnd(ptype, 3);
         if (sc == 9) { /* PushConstant */
            push_size = 256;
            goto next;
         }
         if (!dset[id] || !dbind[id]) goto next;
         uint32_t count = 1;
         for (;;) {
            if (op(t) == 29) { /* OpTypeRuntimeArray */
               count = 16384; t = opnd(t, 2);
            } else if (op(t) == 28) { /* OpTypeArray */
               uint32_t c = opnd(t, 3);
               uint32_t n = op(c) == 43 ? opnd(c, 3) : 1;
               count *= n ? n : 1; t = opnd(t, 2);
            } else break;
         }
         VkDescriptorType dt;
         int ok = 1;
         switch (op(t)) {
         case 30: /* struct */
            if (sc == 2) dt = blk[t] == 2 ? VK_DESCRIPTOR_TYPE_STORAGE_BUFFER : VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER;
            else if (sc == 12) dt = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER;
            else ok = 0;
            break;
         case 26: dt = VK_DESCRIPTOR_TYPE_SAMPLER; break;
         case 27: dt = VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER; break;
         case 25: { /* OpTypeImage: id, sampled type, dim, depth, arrayed, ms, sampled, format */
            uint32_t dim = opnd(t, 3), sampled = opnd(t, 7);
            if (dim == 5) dt = sampled == 2 ? VK_DESCRIPTOR_TYPE_STORAGE_TEXEL_BUFFER : VK_DESCRIPTOR_TYPE_UNIFORM_TEXEL_BUFFER;
            else if (dim == 6) dt = VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT;
            else dt = sampled == 2 ? VK_DESCRIPTOR_TYPE_STORAGE_IMAGE : VK_DESCRIPTOR_TYPE_SAMPLED_IMAGE;
            break;
         }
         case 5341: case 4472: dt = VK_DESCRIPTOR_TYPE_ACCELERATION_STRUCTURE_KHR; break;
         default: ok = 0;
         }
         if (ok) add_binding(dset[id] - 1, dbind[id] - 1, dt, count);
      }
   next:
      i += len;
   }

   VkShaderStageFlagBits stage;
   const char *sname;
   switch (exec_model) {
   case 0: stage = VK_SHADER_STAGE_VERTEX_BIT; sname = "vs"; break;
   case 4: stage = VK_SHADER_STAGE_FRAGMENT_BIT; sname = "fs"; break;
   case 5: stage = VK_SHADER_STAGE_COMPUTE_BIT; sname = "cs"; break;
   case 5365: case 5268: stage = VK_SHADER_STAGE_MESH_BIT_EXT; sname = "ms"; break;
   case 5364: case 5267: stage = VK_SHADER_STAGE_TASK_BIT_EXT; sname = "as"; break;
   case 1: sname = "hs"; printf("RESULT unsupported-stage %s\n", sname); return 4;
   case 2: sname = "ds"; printf("RESULT unsupported-stage %s\n", sname); return 4;
   case 3: sname = "gs"; printf("RESULT unsupported-stage %s\n", sname); return 4;
   default: printf("RESULT unsupported-stage %d\n", exec_model); return 4;
   }

   /* instance + device: named like the phone (driconf matches on these) */
   VkApplicationInfo app = { VK_STRUCTURE_TYPE_APPLICATION_INFO, NULL, "victory.exe", 1, "vkd3d", 0x30001, VK_API_VERSION_1_3 };
   /* vtn errors reach the app only through VK_EXT_debug_utils in NDEBUG builds */
   VkDebugUtilsMessengerCreateInfoEXT dmci = { VK_STRUCTURE_TYPE_DEBUG_UTILS_MESSENGER_CREATE_INFO_EXT, NULL, 0,
      VK_DEBUG_UTILS_MESSAGE_SEVERITY_WARNING_BIT_EXT | VK_DEBUG_UTILS_MESSAGE_SEVERITY_ERROR_BIT_EXT,
      VK_DEBUG_UTILS_MESSAGE_TYPE_GENERAL_BIT_EXT | VK_DEBUG_UTILS_MESSAGE_TYPE_VALIDATION_BIT_EXT |
      VK_DEBUG_UTILS_MESSAGE_TYPE_PERFORMANCE_BIT_EXT, dbg_cb, NULL };
   const char *iext[] = { VK_EXT_DEBUG_UTILS_EXTENSION_NAME };
   VkInstanceCreateInfo ici = { VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, &dmci, 0, &app, 0, NULL, 1, iext };
   VkInstance inst;
   VkResult r = vkCreateInstance(&ici, NULL, &inst);
   if (r) { printf("RESULT no-instance(%d) %s\n", r, sname); return 5; }
   PFN_vkCreateDebugUtilsMessengerEXT cdm =
      (PFN_vkCreateDebugUtilsMessengerEXT)vkGetInstanceProcAddr(inst, "vkCreateDebugUtilsMessengerEXT");
   VkDebugUtilsMessengerEXT messenger;
   if (cdm) cdm(inst, &dmci, NULL, &messenger);
   uint32_t n = 1; VkPhysicalDevice pd;
   r = vkEnumeratePhysicalDevices(inst, &n, &pd);
   if ((r && r != VK_INCOMPLETE) || !n) { printf("RESULT no-device %s\n", sname); return 5; }

   uint32_t next = 0;
   vkEnumerateDeviceExtensionProperties(pd, NULL, &next, NULL);
   VkExtensionProperties *exts = calloc(next, sizeof(*exts));
   vkEnumerateDeviceExtensionProperties(pd, NULL, &next, exts);
   const char **en = calloc(next, sizeof(char *));
   uint32_t nen = 0;
   for (uint32_t i = 0; i < next; i++) {
      /* enable everything the driver offers except what changes nothing here
       * but needs extra structs (portability etc.). */
      if (strstr(exts[i].extensionName, "portability")) continue;
      en[nen++] = exts[i].extensionName;
   }

   VkPhysicalDeviceMeshShaderFeaturesEXT mesh = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_MESH_SHADER_FEATURES_EXT };
   VkPhysicalDeviceMutableDescriptorTypeFeaturesEXT mut = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_MUTABLE_DESCRIPTOR_TYPE_FEATURES_EXT, &mesh };
   VkPhysicalDeviceRobustness2FeaturesEXT rob2 = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_ROBUSTNESS_2_FEATURES_EXT, &mut };
   VkPhysicalDeviceGraphicsPipelineLibraryFeaturesEXT gpl = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_GRAPHICS_PIPELINE_LIBRARY_FEATURES_EXT, &rob2 };
   VkPhysicalDeviceVulkan13Features v13 = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, &gpl };
   VkPhysicalDeviceVulkan12Features v12 = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, &v13 };
   VkPhysicalDeviceVulkan11Features v11 = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_1_FEATURES, &v12 };
   VkPhysicalDeviceFeatures2 f2 = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, &v11 };
   vkGetPhysicalDeviceFeatures2(pd, &f2);
   /* not used by vkd3d for these shaders and they need extra state */
   mesh.multiviewMeshShader = VK_FALSE; mesh.primitiveFragmentShadingRateMeshShader = VK_FALSE;
   mesh.meshShaderQueries = VK_FALSE;
   if (getenv("TUCC_NO_ROBUST")) {
      f2.features.robustBufferAccess = VK_FALSE;
      rob2.robustBufferAccess2 = rob2.robustImageAccess2 = VK_FALSE;
      v13.robustImageAccess = VK_FALSE;
   }

   float prio = 1.0f;
   VkDeviceQueueCreateInfo qci = { VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, NULL, 0, 0, 1, &prio };
   VkDeviceCreateInfo dci = { VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, &f2, 0, 1, &qci, 0, NULL, nen, en, NULL };
   VkDevice dev;
   r = vkCreateDevice(pd, &dci, NULL, &dev);
   if (r) { printf("RESULT no-vkdevice(%d) %s\n", r, sname); return 5; }

   /* set layouts */
   uint32_t maxset = 0;
   for (int i = 0; i < NB; i++) if (B[i].set + 1 > maxset) maxset = B[i].set + 1;
   VkDescriptorSetLayout sl[32] = { 0 };
   if (maxset > 32) maxset = 32;
   for (uint32_t s = 0; s < maxset; s++) {
      VkDescriptorSetLayoutBinding lb[MAXB];
      VkMutableDescriptorTypeListEXT ml[MAXB];
      uint32_t nl = 0; int any_mut = 0;
      for (int i = 0; i < NB; i++) {
         if (B[i].set != s) continue;
         memset(&lb[nl], 0, sizeof(lb[nl]));
         memset(&ml[nl], 0, sizeof(ml[nl]));
         lb[nl].binding = B[i].binding;
         lb[nl].descriptorCount = B[i].count;
         lb[nl].stageFlags = VK_SHADER_STAGE_ALL;
         int mutable_ok = B[i].ntypes > 1 && mut.mutableDescriptorType;
         for (int j = 0; j < B[i].ntypes; j++) {
            VkDescriptorType t = B[i].types[j];
            if (t == VK_DESCRIPTOR_TYPE_SAMPLER || t == VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER ||
                t == VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT || t == VK_DESCRIPTOR_TYPE_ACCELERATION_STRUCTURE_KHR)
               mutable_ok = 0;
         }
         if (mutable_ok) {
            lb[nl].descriptorType = VK_DESCRIPTOR_TYPE_MUTABLE_EXT;
            ml[nl].descriptorTypeCount = B[i].ntypes;
            ml[nl].pDescriptorTypes = B[i].types;
            any_mut = 1;
         } else {
            lb[nl].descriptorType = B[i].types[0];
         }
         nl++;
      }
      VkMutableDescriptorTypeCreateInfoEXT mci = { VK_STRUCTURE_TYPE_MUTABLE_DESCRIPTOR_TYPE_CREATE_INFO_EXT, NULL, nl, ml };
      VkDescriptorSetLayoutCreateInfo lci = { VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, any_mut ? &mci : NULL, 0, nl, lb };
      r = vkCreateDescriptorSetLayout(dev, &lci, NULL, &sl[s]);
      if (r) { printf("RESULT set-layout-fail(%d) %s\n", r, sname); return 5; }
   }
   VkPushConstantRange pcr = { VK_SHADER_STAGE_ALL, 0, push_size };
   VkPipelineLayoutCreateInfo plci = { VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, NULL,
      gpl.graphicsPipelineLibrary && stage != VK_SHADER_STAGE_COMPUTE_BIT ? VK_PIPELINE_LAYOUT_CREATE_INDEPENDENT_SETS_BIT_EXT : 0,
      maxset, sl, push_size ? 1 : 0, &pcr };
   VkPipelineLayout pl;
   r = vkCreatePipelineLayout(dev, &plci, NULL, &pl);
   if (r) { printf("RESULT layout-fail(%d) %s\n", r, sname); return 5; }

   VkShaderModuleCreateInfo smci = { VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, NULL, 0, NW * 4, W };
   VkShaderModule sm;
   r = vkCreateShaderModule(dev, &smci, NULL, &sm);
   if (r) { printf("RESULT module-fail(%d) %s\n", r, sname); return 5; }
   VkPipelineShaderStageCreateInfo ssci = { VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, NULL, 0, stage, sm, entry, NULL };

   VkPipeline p = VK_NULL_HANDLE;
   if (stage == VK_SHADER_STAGE_COMPUTE_BIT) {
      VkComputePipelineCreateInfo cci = { VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO, NULL, 0, ssci, pl, VK_NULL_HANDLE, -1 };
      r = vkCreateComputePipelines(dev, VK_NULL_HANDLE, 1, &cci, NULL, &p);
   } else {
      VkPipelineRenderingCreateInfo rend = { VK_STRUCTURE_TYPE_PIPELINE_RENDERING_CREATE_INFO, NULL, 0, 0, NULL, VK_FORMAT_UNDEFINED, VK_FORMAT_UNDEFINED };
      VkGraphicsPipelineLibraryCreateInfoEXT lib = { VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_LIBRARY_CREATE_INFO_EXT, &rend,
         stage == VK_SHADER_STAGE_FRAGMENT_BIT ? VK_GRAPHICS_PIPELINE_LIBRARY_FRAGMENT_SHADER_BIT_EXT
                                               : VK_GRAPHICS_PIPELINE_LIBRARY_PRE_RASTERIZATION_SHADERS_BIT_EXT };
      VkPipelineViewportStateCreateInfo vp = { VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO, NULL, 0, 1, NULL, 1, NULL };
      VkPipelineRasterizationStateCreateInfo rs = { VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO };
      rs.polygonMode = VK_POLYGON_MODE_FILL; rs.cullMode = VK_CULL_MODE_NONE; rs.frontFace = VK_FRONT_FACE_CLOCKWISE; rs.lineWidth = 1.0f;
      VkPipelineMultisampleStateCreateInfo ms = { VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO };
      ms.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT; ms.minSampleShading = 1.0f;
      VkPipelineDepthStencilStateCreateInfo ds = { VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO };
      VkDynamicState dyns[] = { VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR };
      VkPipelineDynamicStateCreateInfo dyn = { VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO, NULL, 0, 2, dyns };
      VkGraphicsPipelineCreateInfo gci = { VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO, &lib, VK_PIPELINE_CREATE_LIBRARY_BIT_KHR };
      gci.stageCount = 1; gci.pStages = &ssci; gci.layout = pl; gci.basePipelineIndex = -1;
      gci.pDynamicState = &dyn;
      if (stage == VK_SHADER_STAGE_FRAGMENT_BIT) {
         gci.pMultisampleState = &ms; gci.pDepthStencilState = &ds;
      } else {
         gci.pViewportState = &vp; gci.pRasterizationState = &rs;
      }
      r = vkCreateGraphicsPipelines(dev, VK_NULL_HANDLE, 1, &gci, NULL, &p);
   }
   printf("RESULT %d %s\n", r, sname);
   fflush(stdout);
   if (p) vkDestroyPipeline(dev, p, NULL);
   vkDestroyShaderModule(dev, sm, NULL);
   vkDestroyPipelineLayout(dev, pl, NULL);
   for (uint32_t s = 0; s < maxset; s++) if (sl[s]) vkDestroyDescriptorSetLayout(dev, sl[s], NULL);
   vkDestroyDevice(dev, NULL);
   vkDestroyInstance(inst, NULL);
   return r ? 1 : 0;
}
