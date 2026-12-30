float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
float4 shine(float4 under, float3 light) { return float4(under.rgb + max(light, 0.0), under.a); }
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    const float ground = -0.06;
    for (int layer = 0; layer < 2; layer++) {
        float wide = layer == 0 ? 0.075 : 0.105, x = p.x + (layer == 0 ? 0.03 : 0.0), id = floor(x / wide);
        float inside = (fract(x / wide) - 0.5) * wide;
        float loud = band(sound, clamp(abs((id + 0.5) * wide) / (sound.aspect * 0.5), 0.0, 1.0));
        float high = ground + (layer == 0 ? 0.12 : 0.05) + 0.4 * loud * (0.7 + 0.3 * random(id + 40 * float(layer)));
        float d = max(abs(inside) - wide * 0.46, max(p.y - high, ground - p.y));
        float3 wall = layer == 0 ? mix(float3(0.85, 0.95, 0.35), float3(1, 0.42, 0.12), clamp((p.y - ground) * 2.6, 0.0, 1.0)) : float3(0.12, 0.15, 0.17);
        c = over(c, wall, edge(d, sound));
        if (layer == 1) {
            float2 grid = float2(inside / (wide * 0.23), (p.y - ground) / 0.03), cell = floor(grid), q = abs(fract(grid) - 0.5);
            float lit = step(0.45, random(cell.x * 3 + cell.y * 17 + id * 31 + floor(sound.time * 0.7)));
            c = over(c, float3(1, 0.78, 0.35), lit * step(max(q.x, q.y), 0.3) * step(d, -0.006));
        }
    }
    float depth = ground - p.y;
    if (depth > 0) {
        float z = 0.1 / (depth + 0.012), run = z * 1.4 + sound.time * (1.6 + 2.2 * sound.level), reach = 0.05 + depth * 1.75;
        float bend = 0.1 * sin(sound.time * 0.35) * (1 - depth * 2) * smoothstep(0.0, 0.2, depth);
        float x = p.x - bend, d = abs(x) - reach;
        c = over(c, mix(float3(0.28, 0.33, 0.35), float3(0.13, 0.16, 0.18), depth * 2), edge(d, sound));
        c = over(c, fract(run) < 0.5 ? float3(1, 0.42, 0.12) : float3(0.97), edge(abs(d + 0.012 + depth * 0.05) - 0.004 - depth * 0.05, sound));
        c = over(c, float3(0.86, 0.97, 0.36), edge(abs(x) - 0.002 - depth * 0.035, sound) * step(fract(run * 0.7), 0.55));
        c = shine(c, float3(1, 0.95, 0.75) * 0.3 * exp(-abs(x) * (7 - depth * 6)) * step(d, 0.0) * (0.4 + sound.beat));
    }
    return done(c);
}
