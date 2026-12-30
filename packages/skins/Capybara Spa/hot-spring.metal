float noise(float2 p) {
    float2 id = floor(p), at = fract(p);
    at = at * at * (3 - 2 * at);
    float n = id.x + id.y * 57;
    return mix(mix(random(n), random(n + 1), at.x), mix(random(n + 57), random(n + 58), at.x), at.y);
}
float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float box(float2 p, float2 size, float round) {
    float2 q = abs(p) - size + round;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round;
}
float segment(float2 p, float2 a, float2 b) {
    float2 q = p - a, way = b - a;
    return length(q - way * clamp(metal::dot(q, way) / max(metal::dot(way, way), 0.000001), 0.0, 1.0));
}
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
float swell(constant Sound &sound, float x) {
    float sum = 0;
    for (int i = -3; i <= 3; i++) sum += band(sound, x + float(i) * 0.03) * (4 - abs(float(i)));
    return sum / 16;
}
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float t = sound.time, bob = 0.018 * sin(t * 1.4) + 0.05 * sound.bass;
    float2 q = p - float2(0, bob);
    float3 fur = float3(0.62, 0.4, 0.22), dark = float3(0.33, 0.19, 0.1);
    c = over(c, dark, edge(box(q - float2(-0.13, 0.0), float2(0.3, 0.17), 0.15), sound));
    c = over(c, fur, edge(box(q - float2(-0.13, -0.01), float2(0.29, 0.165), 0.15), sound));
    c = over(c, dark, edge(length((q - float2(0.07, 0.265)) * float2(1, 0.8)) - 0.038, sound));
    c = over(c, fur * 1.12, edge(box(q - float2(0.17, 0.12), float2(0.18, 0.125), 0.09), sound));
    c = over(c, fur * 0.82, edge(box(q - float2(0.3, 0.08), float2(0.065, 0.085), 0.05), sound));
    c = over(c, dark, edge(length((q - float2(0.33, 0.12)) * float2(1, 1.6)) - 0.016, sound));
    c = over(c, dark, edge(segment(q, float2(0.27, 0.035), float2(0.34, 0.04)) - 0.005, sound));
    float shut = step(0.12, fract(t * 0.22)) * step(sound.beat, 0.85);
    c = over(c, dark, edge(shut > 0.5 ? segment(q, float2(0.145, 0.165), float2(0.185, 0.16)) - 0.006 : length(q - float2(0.165, 0.165)) - 0.017, sound));
    c = over(c, float3(1, 0.5, 0.45), edge(length((q - float2(0.19, 0.105)) * float2(1, 1.5)) - 0.028, sound) * 0.45);
    float2 fruit = q - float2(0.15, 0.3 + 0.12 * sound.beat * sound.level);
    c = over(c, mix(float3(0.95, 0.52, 0.08), float3(1, 0.78, 0.2), clamp(0.5 + fruit.y * 9, 0.0, 1.0)), edge(length(fruit * float2(1, 1.12)) - 0.062, sound));
    c = over(c, float3(0.2, 0.55, 0.22), edge(length((fruit - float2(0.022, 0.066)) * float2(1, 2)) - 0.024, sound));
    float level = -0.1 + 0.014 * sin(p.x * 11 + t * 2) + 0.09 * (swell(sound, clamp(abs(p.x) / (sound.aspect * 0.5), 0.0, 1.0)) - 0.2);
    c = over(c, mix(float3(0.13, 0.5, 0.52), float3(0.52, 0.9, 0.85), clamp(1 + (p.y - level) * 2.4, 0.0, 1.0)), edge(p.y - level, sound) * 0.9);
    float ripple = sin((p.y - level) * 90 + 3 * sin(p.x * 6 + t));
    c = over(c, float3(0.9, 1, 0.97), smoothstep(0.86, 1.0, ripple) * step(p.y, level) * 0.5);
    for (int i = 0; i < 8; i++) {
        float n = float(i), x = (n + 0.5) / 8 * sound.aspect - sound.aspect * 0.5;
        float loud = sound.levels[int(n) * 2 + 1];
        float2 f = p - float2(x + 0.03 * sin(t * 0.6 + n), -0.17 - 0.13 * random(n + 2) + 0.24 * loud);
        c = over(c, mix(float3(0.93, 0.5, 0.06), float3(1, 0.8, 0.24), clamp(0.5 + f.y * 9, 0.0, 1.0)), edge(length(f * float2(1, 1.1)) - 0.052, sound));
        c = over(c, float3(1, 0.97, 0.8), edge(length(f - float2(-0.018, 0.02)) - 0.009, sound) * 0.8);
        c = over(c, float3(0.2, 0.55, 0.22), edge(length((f - float2(0.014, 0.05)) * float2(1, 2)) - 0.018, sound));
    }
    float steam = noise(float2(p.x * 4 + sin(p.y * 6 + t), p.y * 3.4 - t * 0.7)) * noise(float2(p.x * 7 - t * 0.2, p.y * 4 - t));
    c = over(c, float3(1), smoothstep(0.22, 0.75, steam) * smoothstep(-0.12, 0.1, p.y) * smoothstep(0.5, 0.2, p.y) * (0.45 + 0.5 * sound.treble));
    return done(c);
}
