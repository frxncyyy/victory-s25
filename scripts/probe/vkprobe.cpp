// vkprobe: x64 Vulkan capability dump without the Vulkan SDK (minimal hand-written declarations).
// Loads vulkan-1.dll (winevulkan under Wine), lists device extensions/limits relevant to vkd3d-proton,
// checks mesh-shader features and whether vkCmdDrawMeshTasksEXT resolves on a device with the extension enabled.
// Build: cl /O2 /EHsc /MT vkprobe.cpp      Output: stdout + vkprobe.txt next to the exe.
#include <windows.h>
#include <cstdio>
#include <cstdint>
#include <cstring>
#include <vector>

typedef uint32_t VkFlags; typedef uint32_t VkBool32; typedef uint64_t VkDeviceSize; typedef int32_t VkResult;
typedef struct VkInstance_T* VkInstance; typedef struct VkPhysicalDevice_T* VkPhysicalDevice; typedef struct VkDevice_T* VkDevice;
typedef void (*PFN_vkVoidFunction)(void);
struct VkApplicationInfo { int sType; const void* pNext; const char* pApplicationName; uint32_t appV; const char* pEngineName; uint32_t engV; uint32_t apiVersion; };
struct VkInstanceCreateInfo { int sType; const void* pNext; VkFlags flags; const VkApplicationInfo* pApp; uint32_t lc; const char* const* pl; uint32_t ec; const char* const* pe; };
struct VkExtensionProperties { char extensionName[256]; uint32_t specVersion; };
struct VkPhysicalDeviceProperties { uint32_t apiVersion, driverVersion, vendorID, deviceID; int deviceType; char deviceName[256]; uint8_t uuid[16]; uint8_t limits[504]; uint8_t sparse[20]; };
struct VkPhysicalDeviceProperties2 { int sType; void* pNext; VkPhysicalDeviceProperties properties; };
struct VkPhysicalDeviceDriverProperties { int sType; void* pNext; int driverID; char driverName[256]; char driverInfo[256]; uint8_t conformance[4]; };
struct VkPhysicalDeviceFeatures2 { int sType; void* pNext; VkBool32 f[55]; };
struct VkPhysicalDeviceMeshShaderFeaturesEXT { int sType; void* pNext; VkBool32 taskShader, meshShader, multiviewMeshShader, primitiveFragmentShadingRateMeshShader, meshShaderQueries; };
struct VkDeviceQueueCreateInfo { int sType; const void* pNext; VkFlags flags; uint32_t qfi; uint32_t qc; const float* prio; };
struct VkDeviceCreateInfo { int sType; const void* pNext; VkFlags flags; uint32_t qcic; const VkDeviceQueueCreateInfo* pq; uint32_t lc; const char* const* pl; uint32_t ec; const char* const* pe; const void* pEnabledFeatures; };
struct VkMemoryHeap { VkDeviceSize size; VkFlags flags; };
struct VkMemoryType { VkFlags propertyFlags; uint32_t heapIndex; };
struct VkPhysicalDeviceMemoryProperties { uint32_t typeCount; VkMemoryType types[32]; uint32_t heapCount; VkMemoryHeap heaps[16]; };

typedef PFN_vkVoidFunction (__stdcall *PFN_GIPA)(VkInstance, const char*);
typedef PFN_vkVoidFunction (__stdcall *PFN_GDPA)(VkDevice, const char*);
typedef VkResult (__stdcall *PFN_CI)(const VkInstanceCreateInfo*, const void*, VkInstance*);
typedef VkResult (__stdcall *PFN_EPD)(VkInstance, uint32_t*, VkPhysicalDevice*);
typedef VkResult (__stdcall *PFN_EDEP)(VkPhysicalDevice, const char*, uint32_t*, VkExtensionProperties*);
typedef void (__stdcall *PFN_GPP2)(VkPhysicalDevice, VkPhysicalDeviceProperties2*);
typedef void (__stdcall *PFN_GPF2)(VkPhysicalDevice, VkPhysicalDeviceFeatures2*);
typedef void (__stdcall *PFN_GPMP)(VkPhysicalDevice, VkPhysicalDeviceMemoryProperties*);
typedef VkResult (__stdcall *PFN_CD)(VkPhysicalDevice, const VkDeviceCreateInfo*, const void*, VkDevice*);

static FILE* g_out;
#define LOG(...) do { printf(__VA_ARGS__); if (g_out) { fprintf(g_out, __VA_ARGS__); fflush(g_out);} } while (0)

int main() {
    char path[MAX_PATH]; GetModuleFileNameA(nullptr, path, MAX_PATH);
    char* s = strrchr(path, '\\'); if (s) strcpy(s + 1, "vkprobe.txt");
    g_out = fopen(path, "w");
    HMODULE vk = LoadLibraryA("vulkan-1.dll");
    if (!vk) { LOG("FAIL LoadLibrary vulkan-1.dll %lu\n", GetLastError()); return 2; }
    auto gipa = (PFN_GIPA)GetProcAddress(vk, "vkGetInstanceProcAddr");
    auto createInstance = (PFN_CI)gipa(nullptr, "vkCreateInstance");
    VkApplicationInfo app = { 0, nullptr, "vkprobe", 1, "vkprobe", 1, (1u << 22) | (3u << 12) };
    VkInstanceCreateInfo ici = { 1, nullptr, 0, &app, 0, nullptr, 0, nullptr };
    VkInstance inst = nullptr; VkResult r = createInstance(&ici, nullptr, &inst);
    if (r) { LOG("FAIL vkCreateInstance %d\n", r); return 2; }
    auto epd = (PFN_EPD)gipa(inst, "vkEnumeratePhysicalDevices");
    auto edep = (PFN_EDEP)gipa(inst, "vkEnumerateDeviceExtensionProperties");
    auto gpp2 = (PFN_GPP2)gipa(inst, "vkGetPhysicalDeviceProperties2");
    auto gpf2 = (PFN_GPF2)gipa(inst, "vkGetPhysicalDeviceFeatures2");
    auto gpmp = (PFN_GPMP)gipa(inst, "vkGetPhysicalDeviceMemoryProperties");
    auto cd = (PFN_CD)gipa(inst, "vkCreateDevice");
    auto gdpa = (PFN_GDPA)gipa(inst, "vkGetDeviceProcAddr");
    uint32_t n = 0; epd(inst, &n, nullptr); std::vector<VkPhysicalDevice> pds(n); epd(inst, &n, pds.data());
    LOG("physical devices: %u\n", n);
    for (auto pd : pds) {
        VkPhysicalDeviceDriverProperties drv = { 1000196000, nullptr };
        VkPhysicalDeviceProperties2 p2 = { 1000059001, &drv };
        gpp2(pd, &p2);
        auto& p = p2.properties;
        LOG("device: %s api=%u.%u.%u driverVersion=0x%x vendor=%04x id=%08x\n", p.deviceName, p.apiVersion >> 22, (p.apiVersion >> 12) & 0x3ff, p.apiVersion & 0xfff, p.driverVersion, p.vendorID, p.deviceID);
        LOG("driver: id=%d name=%s info=%s\n", drv.driverID, drv.driverName, drv.driverInfo);
        uint32_t ec = 0; edep(pd, nullptr, &ec, nullptr); std::vector<VkExtensionProperties> ex(ec); edep(pd, nullptr, &ec, ex.data());
        LOG("device extensions: %u\n", ec);
        bool hasMesh = false;
        for (auto& e : ex) { LOG("  ext %s v%u\n", e.extensionName, e.specVersion); if (!strcmp(e.extensionName, "VK_EXT_mesh_shader")) hasMesh = true; }
        VkPhysicalDeviceMeshShaderFeaturesEXT mf = { 1000328000, nullptr };
        VkPhysicalDeviceFeatures2 f2 = { 1000059000, &mf };
        gpf2(pd, &f2);
        LOG("features: shaderInt64=%u shaderFloat64=%u robustBufferAccess=%u textureCompressionBC=%u\n", f2.f[40], f2.f[39], f2.f[0], f2.f[22]);
        LOG("mesh: ext=%d taskShader=%u meshShader=%u\n", hasMesh, mf.taskShader, mf.meshShader);
        VkPhysicalDeviceMemoryProperties mp; gpmp(pd, &mp);
        for (uint32_t i = 0; i < mp.heapCount; ++i) LOG("heap %u: %llu MB flags=%x\n", i, (unsigned long long)(mp.heaps[i].size >> 20), mp.heaps[i].flags);
        for (uint32_t i = 0; i < mp.typeCount; ++i) LOG("type %u: flags=%x heap=%u\n", i, mp.types[i].propertyFlags, mp.types[i].heapIndex);
        if (hasMesh) {
            float prio = 1.0f; VkDeviceQueueCreateInfo q = { 2, nullptr, 0, 0, 1, &prio };
            mf.pNext = nullptr; mf.multiviewMeshShader = 0; mf.primitiveFragmentShadingRateMeshShader = 0; mf.meshShaderQueries = 0;
            const char* exts[] = { "VK_EXT_mesh_shader", "VK_KHR_spirv_1_4", "VK_KHR_shader_float_controls" };
            VkDeviceCreateInfo dci = { 3, &mf, 0, 1, &q, 0, nullptr, 1, exts, nullptr };
            VkDevice dev = nullptr; r = cd(pd, &dci, nullptr, &dev);
            LOG("vkCreateDevice(mesh) = %d\n", r);
            if (!r) LOG("vkCmdDrawMeshTasksEXT = %p, vkCmdDrawMeshTasksIndirectEXT = %p\n", (void*)gdpa(dev, "vkCmdDrawMeshTasksEXT"), (void*)gdpa(dev, "vkCmdDrawMeshTasksIndirectEXT"));
        }
    }
    LOG("DONE\n");
    return 0;
}
