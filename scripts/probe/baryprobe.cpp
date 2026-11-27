// baryprobe: D3D12 SV_Barycentrics / GetAttributeAtVertex check (for Turnip VK_KHR_fragment_shader_barycentric
// under vkd3d-proton). One triangle v0(-1,-1) red w=1, v1(1,-1) green w=2, v2(-1,1) blue w=4 into six 64x64 float RTs:
// RT0 barycentrics, RT1..3 attribute at vertex 0..2, RT4 flat (provoking) value, RT5 smooth - sum(b_k * attr_k).
// Prints the six values at pixels next to each vertex. Expected: bary ~ unit vector k near vertex k; RT1..3 = red,
// green, blue everywhere; RT4 = red (first-vertex provoking); RT5 ~ 0. Output also in baryprobe.txt next to the exe.
#include <windows.h>
#include <d3d12.h>
#include <dxgi1_6.h>
#include <cstdio>
#include <cstdint>
#include <cmath>
#include "bary_bytecode.h"   // g_vs (vs_6_1), g_ps (ps_6_1)

static FILE* g_out;
#define LOG(...) do { printf(__VA_ARGS__); if (g_out) { fprintf(g_out, __VA_ARGS__); fflush(g_out);} } while (0)
#define CHK(x) do { HRESULT _hr = (x); if (FAILED(_hr)) { LOG("FAIL %s -> 0x%08lx (line %d)\n", #x, (unsigned long)_hr, __LINE__); return 2; } } while (0)

int main() {
    char path[MAX_PATH]; GetModuleFileNameA(nullptr, path, MAX_PATH);
    char* s = strrchr(path, '\\'); if (s) strcpy(s + 1, "baryprobe.txt");
    g_out = fopen(path, "w");
    ID3D12Device* dev = nullptr;
    const D3D_FEATURE_LEVEL fls[] = { D3D_FEATURE_LEVEL_12_2, D3D_FEATURE_LEVEL_12_1, D3D_FEATURE_LEVEL_12_0 };
    for (auto fl : fls) if (SUCCEEDED(D3D12CreateDevice(nullptr, fl, IID_PPV_ARGS(&dev)))) break;
    if (!dev) { LOG("FAIL no device\n"); return 2; }
    D3D12_FEATURE_DATA_D3D12_OPTIONS3 o3 = {}; dev->CheckFeatureSupport(D3D12_FEATURE_D3D12_OPTIONS3, &o3, sizeof o3);
    LOG("BarycentricsSupported=%d\n", o3.BarycentricsSupported);

    D3D12_ROOT_SIGNATURE_DESC rsd = {}; ID3DBlob *rsb = nullptr, *err = nullptr;
    CHK(D3D12SerializeRootSignature(&rsd, D3D_ROOT_SIGNATURE_VERSION_1, &rsb, &err));
    ID3D12RootSignature* rs = nullptr; CHK(dev->CreateRootSignature(0, rsb->GetBufferPointer(), rsb->GetBufferSize(), IID_PPV_ARGS(&rs)));
    const int N = 6;
    D3D12_GRAPHICS_PIPELINE_STATE_DESC pd = {};
    pd.pRootSignature = rs; pd.VS = { g_vs, sizeof g_vs }; pd.PS = { g_ps, sizeof g_ps };
    pd.BlendState.RenderTarget[0].RenderTargetWriteMask = 0xf;
    for (int k = 1; k < N; ++k) pd.BlendState.RenderTarget[k].RenderTargetWriteMask = 0xf;
    pd.BlendState.IndependentBlendEnable = TRUE;
    pd.SampleMask = ~0u; pd.RasterizerState.FillMode = D3D12_FILL_MODE_SOLID; pd.RasterizerState.CullMode = D3D12_CULL_MODE_NONE;
    pd.RasterizerState.DepthClipEnable = TRUE; pd.PrimitiveTopologyType = D3D12_PRIMITIVE_TOPOLOGY_TYPE_TRIANGLE;
    pd.NumRenderTargets = N; for (int k = 0; k < N; ++k) pd.RTVFormats[k] = DXGI_FORMAT_R32G32B32A32_FLOAT;
    pd.SampleDesc.Count = 1;
    ID3D12PipelineState* ps = nullptr; CHK(dev->CreateGraphicsPipelineState(&pd, IID_PPV_ARGS(&ps)));

    D3D12_HEAP_PROPERTIES hpDef = { D3D12_HEAP_TYPE_DEFAULT }, hpRb = { D3D12_HEAP_TYPE_READBACK };
    D3D12_RESOURCE_DESC td = {}; td.Dimension = D3D12_RESOURCE_DIMENSION_TEXTURE2D; td.Width = 64; td.Height = 64; td.DepthOrArraySize = 1;
    td.MipLevels = 1; td.Format = DXGI_FORMAT_R32G32B32A32_FLOAT; td.SampleDesc.Count = 1; td.Flags = D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET;
    D3D12_CLEAR_VALUE cv = { DXGI_FORMAT_R32G32B32A32_FLOAT, {-9, -9, -9, 0} };
    ID3D12Resource* rt[N]; ID3D12Resource* rb[N];
    D3D12_RESOURCE_DESC bd = {}; bd.Dimension = D3D12_RESOURCE_DIMENSION_BUFFER; bd.Width = 1024 * 64; bd.Height = 1; bd.DepthOrArraySize = 1;
    bd.MipLevels = 1; bd.SampleDesc.Count = 1; bd.Layout = D3D12_TEXTURE_LAYOUT_ROW_MAJOR;
    D3D12_DESCRIPTOR_HEAP_DESC rhd = { D3D12_DESCRIPTOR_HEAP_TYPE_RTV, N }; ID3D12DescriptorHeap* rtvh = nullptr; CHK(dev->CreateDescriptorHeap(&rhd, IID_PPV_ARGS(&rtvh)));
    UINT inc = dev->GetDescriptorHandleIncrementSize(D3D12_DESCRIPTOR_HEAP_TYPE_RTV);
    D3D12_CPU_DESCRIPTOR_HANDLE rtv[N];
    for (int k = 0; k < N; ++k) {
        CHK(dev->CreateCommittedResource(&hpDef, D3D12_HEAP_FLAG_NONE, &td, D3D12_RESOURCE_STATE_RENDER_TARGET, &cv, IID_PPV_ARGS(&rt[k])));
        CHK(dev->CreateCommittedResource(&hpRb, D3D12_HEAP_FLAG_NONE, &bd, D3D12_RESOURCE_STATE_COPY_DEST, nullptr, IID_PPV_ARGS(&rb[k])));
        rtv[k] = rtvh->GetCPUDescriptorHandleForHeapStart(); rtv[k].ptr += k * inc; dev->CreateRenderTargetView(rt[k], nullptr, rtv[k]);
    }
    D3D12_COMMAND_QUEUE_DESC qd = { D3D12_COMMAND_LIST_TYPE_DIRECT }; ID3D12CommandQueue* q = nullptr; CHK(dev->CreateCommandQueue(&qd, IID_PPV_ARGS(&q)));
    ID3D12CommandAllocator* ca = nullptr; CHK(dev->CreateCommandAllocator(D3D12_COMMAND_LIST_TYPE_DIRECT, IID_PPV_ARGS(&ca)));
    ID3D12GraphicsCommandList* cl = nullptr; CHK(dev->CreateCommandList(0, D3D12_COMMAND_LIST_TYPE_DIRECT, ca, ps, IID_PPV_ARGS(&cl)));
    const float clr[4] = { -9, -9, -9, 0 };
    for (int k = 0; k < N; ++k) cl->ClearRenderTargetView(rtv[k], clr, 0, nullptr);
    cl->OMSetRenderTargets(N, rtv, FALSE, nullptr); cl->SetGraphicsRootSignature(rs);
    D3D12_VIEWPORT vp = { 0, 0, 64, 64, 0, 1 }; D3D12_RECT sc = { 0, 0, 64, 64 }; cl->RSSetViewports(1, &vp); cl->RSSetScissorRects(1, &sc);
    cl->IASetPrimitiveTopology(D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST); cl->DrawInstanced(3, 1, 0, 0);
    for (int k = 0; k < N; ++k) {
        D3D12_RESOURCE_BARRIER b = {}; b.Type = D3D12_RESOURCE_BARRIER_TYPE_TRANSITION; b.Transition.pResource = rt[k];
        b.Transition.StateBefore = D3D12_RESOURCE_STATE_RENDER_TARGET; b.Transition.StateAfter = D3D12_RESOURCE_STATE_COPY_SOURCE; cl->ResourceBarrier(1, &b);
        D3D12_TEXTURE_COPY_LOCATION dst = { rb[k], D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT };
        dst.PlacedFootprint.Footprint = { DXGI_FORMAT_R32G32B32A32_FLOAT, 64, 64, 1, 1024 };
        D3D12_TEXTURE_COPY_LOCATION src = { rt[k], D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX };
        cl->CopyTextureRegion(&dst, 0, 0, 0, &src, nullptr);
    }
    CHK(cl->Close());
    ID3D12CommandList* lists[] = { cl }; q->ExecuteCommandLists(1, lists);
    ID3D12Fence* f = nullptr; CHK(dev->CreateFence(0, D3D12_FENCE_FLAG_NONE, IID_PPV_ARGS(&f))); HANDLE ev = CreateEventA(nullptr, FALSE, FALSE, nullptr);
    CHK(q->Signal(f, 1)); CHK(f->SetEventOnCompletion(1, ev)); if (WaitForSingleObject(ev, 10000) != WAIT_OBJECT_0) { LOG("FAIL GPU timeout\n"); return 2; }
    const char* names[N] = { "bary", "attr@v0", "attr@v1", "attr@v2", "flat", "smooth-sum" };
    const int px[3][2] = { {2, 61}, {58, 62}, {1, 4} };   // texels next to v0 (bottom-left), v1 (bottom-right), v2 (top-left)
    float* m[N];
    for (int k = 0; k < N; ++k) { D3D12_RANGE r = { 0, 1024 * 64 }; CHK(rb[k]->Map(0, &r, (void**)&m[k])); }
    bool ok = true; float worst = 0;
    for (int v = 0; v < 3; ++v) {
        LOG("near v%d (x=%d y=%d):\n", v, px[v][0], px[v][1]);
        for (int k = 0; k < N; ++k) {
            float* t = m[k] + px[v][1] * 256 + px[v][0] * 4;
            LOG("  %-10s %8.4f %8.4f %8.4f\n", names[k], t[0], t[1], t[2]);
        }
        float* b = m[0] + px[v][1] * 256 + px[v][0] * 4;
        if (b[v] < 0.7f) ok = false;                                  // weight of the nearest vertex dominates
        for (int a = 0; a < 3; ++a) {
            float* t = m[1 + a] + px[v][1] * 256 + px[v][0] * 4;     // attribute at vertex a = unit colour a
            for (int c = 0; c < 3; ++c) if (fabsf(t[c] - (c == a ? 1.f : 0.f)) > 0.01f) ok = false;
        }
        float* fl = m[4] + px[v][1] * 256 + px[v][0] * 4; if (fabsf(fl[0] - 1) > 0.01f) ok = false;   // flat = v0 red
        float* d = m[5] + px[v][1] * 256 + px[v][0] * 4;
        for (int c = 0; c < 3; ++c) worst = fmaxf(worst, fabsf(d[c]));
    }
    if (worst > 0.02f) ok = false;
    LOG("max |smooth - sum(b*attr)| = %f\nRESULT: barycentrics %s\n", worst, ok ? "PASS" : "FAIL");
    return ok ? 0 : 3;
}
