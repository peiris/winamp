float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

constant float bayer[16] = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 };
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    const float dots = 150;
    float2 id = floor(p * dots), at = (id + 0.5) / dots;
    float t = sound.time, field = 0;
    float2 slope = float2(0);
    for (int i = 0; i < 9; i++) {
        float n = float(i), loud = sound.levels[int(n) * 2];
        float2 middle = float2(sin(t * (0.21 + 0.05 * n) + n * 2.4) * sound.aspect * 0.36, cos(t * (0.27 + 0.04 * n) + n * 1.3) * 0.26);
        float size = 0.05 + 0.105 * loud;
        float2 q = at - middle;
        float power = size * size / max(metal::dot(q, q), 0.0002);
        field += power;
        slope += q * power / max(length(q), 0.01);
    }
    float inside = step(1, field);
    float2 lean = slope / max(field, 0.001);
    float bright = clamp(0.62 + 0.75 * (lean.y - lean.x) - 0.45 * smoothstep(2.4, 1.0, field), 0.0, 1.0);
    int2 cell = int2(fmod(id + 4000, 4.0));
    float limit = (bayer[cell.y * 4 + cell.x] + 0.5) / 16;
    if (inside > 0) c = over(c, float3(step(limit, bright)), 1);
    else if (field > 0.86) c = over(c, float3(0), 1);
    else {
        float shade = 0.34 * band(sound, clamp(abs(at.x) / (sound.aspect * 0.5), 0.0, 1.0)) * smoothstep(0.5, -0.5, at.y) + 0.12 * smoothstep(0.35, 0.86, field);
        c = over(c, float3(0), step(limit, shade));
    }
    float2 frame = float2(0.3 + 0.12 * sin(t * 0.4), 0.2 + 0.08 * cos(t * 0.5)) + 0.05 * sound.beat;
    float2 q = abs(at - float2(0.16 * sin(t * 0.3) * sound.aspect, 0)) - frame;
    float line = max(q.x, q.y);
    if (abs(line) < 0.75 / dots) {
        float ants = fmod(id.x + id.y + floor(t * 12) + 8000, 8.0);
        c = over(c, float3(ants < 4 ? 0.0 : 1.0), 1);
    }
    return done(c);
}
