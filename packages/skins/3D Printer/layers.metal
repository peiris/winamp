float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float box(float2 p, float2 size, float round) {
    float2 q = abs(p) - size + round;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round;
}
float segment(float2 p, float2 a, float2 b) {
    float2 q = p - a, way = b - a;
    return length(q - way * clamp(metal::dot(q, way) / max(metal::dot(way, way), 0.000001), 0.0, 1.0));
}
float triangle(float2 p, float2 a, float2 b, float2 c) {
    float near = min(segment(p, a, b), min(segment(p, b, c), segment(p, c, a)));
    float x = (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x);
    float y = (c.x - b.x) * (p.y - b.y) - (c.y - b.y) * (p.x - b.x);
    float z = (a.x - c.x) * (p.y - c.y) - (a.y - c.y) * (p.x - c.x);
    return (x > 0 && y > 0 && z > 0) || (x < 0 && y < 0 && z < 0) ? -near : near;
}
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
float4 shine(float4 under, float3 light) { return float4(under.rgb + max(light, 0.0), under.a); }
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    const float tall = 0.036, rate = 2.2, top = 0.16;
    c = over(c, float3(0.5, 0.53, 0.58), edge(box(p - float2(0, -0.445), float2(0.62, 0.022), 0.01), sound));
    float flow = sound.time * rate, f = fract(flow), s = (top - p.y) / tall + f, k = floor(s);
    float nozzle = 0;
    for (int i = 0; i < 2; i++) {
        float n = i == 0 ? k : 0.0, id = floor(flow) - n, age = max(0.0, flow - id) / rate;
        float2 low = past(sound, from, 0.08, age), high = past(sound, from, 0.4, age);
        float wide = 0.1 + 0.36 * (low.x + low.y) * 0.5 + 0.2 * (high.x + high.y) * 0.5 + 0.04 * sin(id * 0.4);
        float head = (fract(id * 0.5) > 0.25 ? -1 : 1) * mix(-wide, wide, f);
        if (i == 1) { nozzle = head; break; }
        if (n < 0 || p.y < -0.42) continue;
        float v = fract(s) - 0.5, d = length(float2(max(abs(p.x) - wide + tall * 0.5, 0.0), v * tall)) - tall * 0.5;
        float laid = n > 0 ? 1.0 : step(0.0, (head - p.x) * (fract(id * 0.5) > 0.25 ? -1 : 1));
        float3 ink = mix(float3(1, 0.42, 0.08), float3(1, 0.68, 0.36), 0.5 + 0.5 * sin(id * 0.25));
        ink *= (0.62 + 0.5 * sqrt(max(0.0, 1 - 4 * v * v))) * (1 - 0.35 * abs(p.x) / (wide + 0.01));
        ink = mix(ink, float3(1, 0.93, 0.8), exp(-age * 3) * 0.8);
        c = over(c, ink, edge(d, sound) * laid);
    }
    float2 q = p - float2(nozzle, top + 0.02);
    c = over(c, float3(0.5, 0.53, 0.58), edge(box(p - float2(0, top + 0.17), float2(0.72, 0.012), 0.01), sound));
    c = over(c, float3(0.16, 0.17, 0.2), edge(box(q - float2(0, 0.15), float2(0.085, 0.07), 0.014), sound));
    c = over(c, float3(1, 0.55, 0.2) * (0.5 + 0.5 * sound.level), edge(box(q - float2(0, 0.16), float2(0.05, 0.008), 0.004), sound));
    c = over(c, float3(0.86, 0.64, 0.3), edge(triangle(q, float2(-0.045, 0.08), float2(0.045, 0.08), float2(0, -0.005)), sound));
    c = shine(c, float3(1, 0.5, 0.15) * (0.25 + sound.level) * exp(-length(q) * 26));
    return done(c);
}
