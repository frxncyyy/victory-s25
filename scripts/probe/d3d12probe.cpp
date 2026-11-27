// d3d12probe: minimal x64 D3D12 capability + mesh-shader test for Wine/vkd3d-proton on Android.
// Build (x64 Native Tools):  cl /O2 /EHsc d3d12probe.cpp /link d3d12.lib dxgi.lib
// Output: text report on stdout and in d3d12probe.txt next to the exe. Exit 0 = mesh triangle verified.
#include <windows.h>
#include <d3d12.h>
#include <dxgi1_6.h>
#include <cstdio>
#include <cstdint>
#include "ms_bytecode.h"   // g_ms, g_ps (compiled with dxc -T ms_6_5 / ps_6_5)

static FILE* g_out;
#define LOG(...) do { printf(__VA_ARGS__); if (g_out) { fprintf(g_out, __VA_ARGS__); fflush(g_out);} } while (0)
#define CHK(x) do { HRESULT _hr = (x); if (FAILED(_hr)) { LOG("FAIL %s -> 0x%08lx (line %d)\n", #x, (unsigned long)_hr, __LINE__); return 2; } } while (0)

static LONG CALLBACK veh(EXCEPTION_POINTERS* e) {
    if (e->ExceptionRecord->ExceptionCode >= 0xC0000000u) LOG("EXCEPTION 0x%08lx at %p\n",(unsigned long)e->ExceptionRecord->ExceptionCode, e->ExceptionRecord->ExceptionAddress);
    return EXCEPTION_CONTINUE_SEARCH;
}

int main() {
    AddVectoredExceptionHandler(1, veh);
    char path[MAX_PATH]; GetModuleFileNameA(nullptr, path, MAX_PATH);
    char* s = strrchr(path, '\\'); if (s) strcpy(s + 1, "d3d12probe.txt");
    g_out = fopen(path, "w");

    IDXGIFactory4* fac = nullptr; CHK(CreateDXGIFactory2(0, IID_PPV_ARGS(&fac)));
    IDXGIAdapter1* ad = nullptr;
    for (UINT i = 0; fac->EnumAdapters1(i, &ad) != DXGI_ERROR_NOT_FOUND; ++i) {
        DXGI_ADAPTER_DESC1 d; ad->GetDesc1(&d);
        LOG("adapter %u: %ls vendor=%04x device=%04x dedicated=%llu MB shared=%llu MB\n", i, d.Description, d.VendorId, d.DeviceId,
            (unsigned long long)d.DedicatedVideoMemory >> 20, (unsigned long long)d.SharedSystemMemory >> 20);
        if (!(d.Flags & DXGI_ADAPTER_FLAG_SOFTWARE)) break;
        ad->Release(); ad = nullptr;
    }
    const D3D_FEATURE_LEVEL fls[] = { D3D_FEATURE_LEVEL_12_2, D3D_FEATURE_LEVEL_12_1, D3D_FEATURE_LEVEL_12_0, D3D_FEATURE_LEVEL_11_1, D3D_FEATURE_LEVEL_11_0 };
    ID3D12Device* dev = nullptr; D3D_FEATURE_LEVEL got = (D3D_FEATURE_LEVEL)0;
    for (auto fl : fls) if (SUCCEEDED(D3D12CreateDevice(ad, fl, IID_PPV_ARGS(&dev)))) { got = fl; break; }
    if (!dev) { LOG("FAIL no D3D12 device\n"); return 2; }
    LOG("device feature level: 0x%x\n", got);

    D3D12_FEATURE_DATA_SHADER_MODEL sm = { D3D_SHADER_MODEL_6_8 };
    while (FAILED(dev->CheckFeatureSupport(D3D12_FEATURE_SHADER_MODEL, &sm, sizeof sm)) && sm.HighestShaderModel > D3D_SHADER_MODEL_5_1)
        sm.HighestShaderModel = (D3D_SHADER_MODEL)(sm.HighestShaderModel - 1);
    LOG("highest shader model: 0x%x\n", sm.HighestShaderModel);
    D3D12_FEATURE_DATA_D3D12_OPTIONS o = {}; dev->CheckFeatureSupport(D3D12_FEATURE_D3D12_OPTIONS, &o, sizeof o);
    LOG("ResourceBindingTier=%d TiledResourcesTier=%d ResourceHeapTier=%d DoublePrecision=%d TypedUAVLoadAdditionalFormats=%d ROVs=%d\n",
        o.ResourceBindingTier, o.TiledResourcesTier, o.ResourceHeapTier, o.DoublePrecisionFloatShaderOps, o.TypedUAVLoadAdditionalFormats, o.ROVsSupported);
    D3D12_FEATURE_DATA_D3D12_OPTIONS1 o1 = {}; dev->CheckFeatureSupport(D3D12_FEATURE_D3D12_OPTIONS1, &o1, sizeof o1);
    LOG("WaveOps=%d WaveLaneCountMin=%u Max=%u Int64ShaderOps=%d\n", o1.WaveOps, o1.WaveLaneCountMin, o1.WaveLaneCountMax, o1.Int64ShaderOps);
    D3D12_FEATURE_DATA_D3D12_OPTIONS5 o5 = {}; dev->CheckFeatureSupport(D3D12_FEATURE_D3D12_OPTIONS5, &o5, sizeof o5);
    LOG("RaytracingTier=%d RenderPassesTier=%d\n", o5.RaytracingTier, o5.RenderPassesTier);
    D3D12_FEATURE_DATA_D3D12_OPTIONS7 o7 = {}; dev->CheckFeatureSupport(D3D12_FEATURE_D3D12_OPTIONS7, &o7, sizeof o7);
    LOG("MeshShaderTier=%d SamplerFeedbackTier=%d\n", o7.MeshShaderTier, o7.SamplerFeedbackTier);
    D3D12_FEATURE_DATA_D3D12_OPTIONS9 o9 = {}; dev->CheckFeatureSupport(D3D12_FEATURE_D3D12_OPTIONS9, &o9, sizeof o9);
    LOG("AtomicInt64OnTyped=%d AtomicInt64OnGroupShared=%d WaveMMATier=%d\n", o9.AtomicInt64OnTypedResourceSupported, o9.AtomicInt64OnGroupSharedSupported, o9.WaveMMATier);
    D3D12_FEATURE_DATA_D3D12_OPTIONS11 o11 = {}; dev->CheckFeatureSupport(D3D12_FEATURE_D3D12_OPTIONS11, &o11, sizeof o11);
    LOG("AtomicInt64OnDescriptorHeapResource=%d\n", o11.AtomicInt64OnDescriptorHeapResourceSupported);
    D3D12_FEATURE_DATA_D3D12_OPTIONS12 o12 = {}; dev->CheckFeatureSupport(D3D12_FEATURE_D3D12_OPTIONS12, &o12, sizeof o12);
    LOG("EnhancedBarriers=%d\n", o12.EnhancedBarriersSupported);
    D3D12_FEATURE_DATA_ARCHITECTURE1 ar = {}; dev->CheckFeatureSupport(D3D12_FEATURE_ARCHITECTURE1, &ar, sizeof ar);
    LOG("UMA=%d CacheCoherentUMA=%d\n", ar.UMA, ar.CacheCoherentUMA);
    // Large bindless heap test (SM6.6 titles want ~1M descriptors).
    static const UINT heapSizes[] = { 1000000u, 500000u, 262144u, 65536u };
    for (UINT n : heapSizes) {
        D3D12_DESCRIPTOR_HEAP_DESC hd = { D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV, n, D3D12_DESCRIPTOR_HEAP_FLAG_SHADER_VISIBLE, 0 };
        ID3D12DescriptorHeap* h = nullptr; HRESULT hr = dev->CreateDescriptorHeap(&hd, IID_PPV_ARGS(&h));
        LOG("shader-visible CBV_SRV_UAV heap %u: 0x%08lx\n", n, (unsigned long)hr);
        if (h) { h->Release(); break; }
    }
    if (o7.MeshShaderTier == D3D12_MESH_SHADER_TIER_NOT_SUPPORTED) { LOG("RESULT: mesh shaders NOT supported\n"); return 1; }

    // Mesh-shader triangle into a 64x64 RT, read back the centre pixel.
    LOG("step: %s\n", "pso: query Device2");
    ID3D12Device2* dev2 = nullptr; CHK(dev->QueryInterface(IID_PPV_ARGS(&dev2)));
    D3D12_ROOT_SIGNATURE_DESC rsd = {}; ID3DBlob *rsb = nullptr, *err = nullptr;
    CHK(D3D12SerializeRootSignature(&rsd, D3D_ROOT_SIGNATURE_VERSION_1, &rsb, &err));
    ID3D12RootSignature* rs = nullptr; CHK(dev->CreateRootSignature(0, rsb->GetBufferPointer(), rsb->GetBufferSize(), IID_PPV_ARGS(&rs)));
    struct alignas(void*) { D3D12_PIPELINE_STATE_SUBOBJECT_TYPE t0; ID3D12RootSignature* rs;
        alignas(void*) D3D12_PIPELINE_STATE_SUBOBJECT_TYPE t1; D3D12_SHADER_BYTECODE ms;
        alignas(void*) D3D12_PIPELINE_STATE_SUBOBJECT_TYPE t2; D3D12_SHADER_BYTECODE ps;
        alignas(void*) D3D12_PIPELINE_STATE_SUBOBJECT_TYPE t3; D3D12_RT_FORMAT_ARRAY rtf;
        alignas(void*) D3D12_PIPELINE_STATE_SUBOBJECT_TYPE t4; D3D12_RASTERIZER_DESC rast; } pso = {};
    pso.t0 = D3D12_PIPELINE_STATE_SUBOBJECT_TYPE_ROOT_SIGNATURE; pso.rs = rs;
    pso.t1 = D3D12_PIPELINE_STATE_SUBOBJECT_TYPE_MS; pso.ms = { g_ms, sizeof g_ms };
    pso.t2 = D3D12_PIPELINE_STATE_SUBOBJECT_TYPE_PS; pso.ps = { g_ps, sizeof g_ps };
    pso.t3 = D3D12_PIPELINE_STATE_SUBOBJECT_TYPE_RENDER_TARGET_FORMATS; pso.rtf.NumRenderTargets = 1; pso.rtf.RTFormats[0] = DXGI_FORMAT_R8G8B8A8_UNORM;
    pso.t4 = D3D12_PIPELINE_STATE_SUBOBJECT_TYPE_RASTERIZER; pso.rast.FillMode = D3D12_FILL_MODE_SOLID; pso.rast.CullMode = D3D12_CULL_MODE_NONE; pso.rast.DepthClipEnable = TRUE;
    D3D12_PIPELINE_STATE_STREAM_DESC sd = { sizeof pso, &pso };
    LOG("step: %s\n", "pso: create pipeline state");
    ID3D12PipelineState* ps = nullptr; CHK(dev2->CreatePipelineState(&sd, IID_PPV_ARGS(&ps)));

    D3D12_HEAP_PROPERTIES hpDef = { D3D12_HEAP_TYPE_DEFAULT }, hpRb = { D3D12_HEAP_TYPE_READBACK };
    D3D12_RESOURCE_DESC td = {}; td.Dimension = D3D12_RESOURCE_DIMENSION_TEXTURE2D; td.Width = 64; td.Height = 64; td.DepthOrArraySize = 1; td.MipLevels = 1;
    td.Format = DXGI_FORMAT_R8G8B8A8_UNORM; td.SampleDesc.Count = 1; td.Flags = D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET;
    D3D12_CLEAR_VALUE cv = { DXGI_FORMAT_R8G8B8A8_UNORM, {0, 0, 0, 1} };
    LOG("step: %s\n", "res: create RT");
    ID3D12Resource* rt = nullptr; CHK(dev->CreateCommittedResource(&hpDef, D3D12_HEAP_FLAG_NONE, &td, D3D12_RESOURCE_STATE_RENDER_TARGET, &cv, IID_PPV_ARGS(&rt)));
    D3D12_RESOURCE_DESC bd = {}; bd.Dimension = D3D12_RESOURCE_DIMENSION_BUFFER; bd.Width = 256 * 64; bd.Height = 1; bd.DepthOrArraySize = 1; bd.MipLevels = 1; bd.SampleDesc.Count = 1; bd.Layout = D3D12_TEXTURE_LAYOUT_ROW_MAJOR;
    ID3D12Resource* rb = nullptr; CHK(dev->CreateCommittedResource(&hpRb, D3D12_HEAP_FLAG_NONE, &bd, D3D12_RESOURCE_STATE_COPY_DEST, nullptr, IID_PPV_ARGS(&rb)));
    D3D12_DESCRIPTOR_HEAP_DESC rhd = { D3D12_DESCRIPTOR_HEAP_TYPE_RTV, 1 }; ID3D12DescriptorHeap* rtvh = nullptr; CHK(dev->CreateDescriptorHeap(&rhd, IID_PPV_ARGS(&rtvh)));
    auto rtv = rtvh->GetCPUDescriptorHandleForHeapStart(); dev->CreateRenderTargetView(rt, nullptr, rtv);

    LOG("step: %s\n", "cmd: create queue/list");
    D3D12_COMMAND_QUEUE_DESC qd = { D3D12_COMMAND_LIST_TYPE_DIRECT }; ID3D12CommandQueue* q = nullptr; CHK(dev->CreateCommandQueue(&qd, IID_PPV_ARGS(&q)));
    ID3D12CommandAllocator* ca = nullptr; CHK(dev->CreateCommandAllocator(D3D12_COMMAND_LIST_TYPE_DIRECT, IID_PPV_ARGS(&ca)));
    ID3D12GraphicsCommandList6* cl = nullptr; CHK(dev->CreateCommandList(0, D3D12_COMMAND_LIST_TYPE_DIRECT, ca, ps, IID_PPV_ARGS(&cl)));
    const float clr[4] = { 0, 0, 0, 1 }; cl->ClearRenderTargetView(rtv, clr, 0, nullptr);
    cl->OMSetRenderTargets(1, &rtv, FALSE, nullptr); cl->SetGraphicsRootSignature(rs);
    D3D12_VIEWPORT vp = { 0, 0, 64, 64, 0, 1 }; D3D12_RECT sc = { 0, 0, 64, 64 }; cl->RSSetViewports(1, &vp); cl->RSSetScissorRects(1, &sc);
    LOG("step: %s\n", "cmd: DispatchMesh");
    cl->DispatchMesh(1, 1, 1);
    D3D12_RESOURCE_BARRIER b = {}; b.Type = D3D12_RESOURCE_BARRIER_TYPE_TRANSITION; b.Transition.pResource = rt; b.Transition.Subresource = 0;
    b.Transition.StateBefore = D3D12_RESOURCE_STATE_RENDER_TARGET; b.Transition.StateAfter = D3D12_RESOURCE_STATE_COPY_SOURCE; cl->ResourceBarrier(1, &b);
    D3D12_TEXTURE_COPY_LOCATION dst = { rb, D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT }; dst.PlacedFootprint.Footprint = { DXGI_FORMAT_R8G8B8A8_UNORM, 64, 64, 1, 256 };
    D3D12_TEXTURE_COPY_LOCATION src = { rt, D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX }; src.SubresourceIndex = 0;
    cl->CopyTextureRegion(&dst, 0, 0, 0, &src, nullptr); CHK(cl->Close());
    LOG("step: %s\n", "submit: execute");
    ID3D12CommandList* lists[] = { cl }; q->ExecuteCommandLists(1, lists);
    ID3D12Fence* f = nullptr; CHK(dev->CreateFence(0, D3D12_FENCE_FLAG_NONE, IID_PPV_ARGS(&f))); HANDLE ev = CreateEventA(nullptr, FALSE, FALSE, nullptr);
    CHK(q->Signal(f, 1)); CHK(f->SetEventOnCompletion(1, ev)); if (WaitForSingleObject(ev, 10000) != WAIT_OBJECT_0) { LOG("FAIL GPU timeout\n"); return 2; }
    LOG("device removed reason: 0x%08lx\n", (unsigned long)dev->GetDeviceRemovedReason());
    LOG("step: %s\n", "readback: map");
    uint8_t* p = nullptr; D3D12_RANGE r = { 0, 256 * 64 }; CHK(rb->Map(0, &r, (void**)&p));
    uint32_t centre = *(uint32_t*)(p + 32 * 256 + 32 * 4), corner = *(uint32_t*)(p + 1 * 256 + 62 * 4);
    LOG("pixel centre=0x%08x corner=0x%08x\n", centre, corner);
    bool ok = (centre == 0xff00ff00u) && (corner == 0xff000000u);   // green inside, black outside (RGBA little-endian)
    LOG("RESULT: mesh-shader triangle %s\n", ok ? "PASS" : "FAIL");
    return ok ? 0 : 3;
}
