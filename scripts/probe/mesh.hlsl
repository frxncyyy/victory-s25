// Mesh shader: one triangle covering the centre of the viewport, green pixel shader.
struct V { float4 pos : SV_Position; };
[outputtopology("triangle")]
[numthreads(3, 1, 1)]
void ms_main(uint tid : SV_GroupThreadID, out vertices V verts[3], out indices uint3 tris[1]) {
    SetMeshOutputCounts(3, 1);
    float2 p[3] = { float2(-0.6, -0.6), float2(0.0, 0.7), float2(0.6, -0.6) };
    verts[tid].pos = float4(p[tid], 0.5, 1.0);
    if (tid == 0) tris[0] = uint3(0, 1, 2);
}
float4 ps_main(V v) : SV_Target { return float4(0, 1, 0, 1); }
