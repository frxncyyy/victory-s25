// Barycentrics probe shaders (SM 6.1): one triangle, red/green/blue vertices with different w.
struct VSOut {
    float4 pos : SV_Position;
    nointerpolation float3 col : COLOR0;   // per-vertex value (GetAttributeAtVertex / flat)
    float3 smooth : COLOR1;               // same value, perspective-interpolated
};

VSOut vs_main(uint id : SV_VertexID) {
    const float2 p[3] = { float2(-1, -1), float2(1, -1), float2(-1, 1) };
    const float3 c[3] = { float3(1, 0, 0), float3(0, 1, 0), float3(0, 0, 1) };
    const float w[3] = { 1.0, 2.0, 4.0 };
    VSOut o;
    o.pos = float4(p[id] * w[id], 0.5 * w[id], w[id]);
    o.col = c[id];
    o.smooth = c[id];
    return o;
}

struct PSOut {
    float4 bary : SV_Target0;
    float4 v0 : SV_Target1;
    float4 v1 : SV_Target2;
    float4 v2 : SV_Target3;
    float4 flat : SV_Target4;
    float4 diff : SV_Target5;
};

PSOut ps_main(VSOut i, float3 b : SV_Barycentrics) {
    PSOut o;
    float3 a0 = GetAttributeAtVertex(i.col, 0);
    float3 a1 = GetAttributeAtVertex(i.col, 1);
    float3 a2 = GetAttributeAtVertex(i.col, 2);
    o.bary = float4(b, 1);
    o.v0 = float4(a0, 1);
    o.v1 = float4(a1, 1);
    o.v2 = float4(a2, 1);
    o.flat = float4(i.col, 1);
    o.diff = float4(i.smooth - (b.x * a0 + b.y * a1 + b.z * a2), 1);
    return o;
}
