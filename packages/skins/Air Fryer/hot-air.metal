float noise(float2 p) {
    float2 id = floor(p), at = fract(p);
    at = at * at * (3 - 2 * at);
    float n = id.x + id.y * 57;
    return mix(mix(random(n), random(n + 1), at.x), mix(random(n + 57), random(n + 58), at.x), at.y);
}
float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float2 spin(float2 p, float angle) {
    float c = cos(angle), s = sin(angle);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}
float box(float2 p, float2 size, float round) {
    float2 q = abs(p) - size + round;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round;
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
    float air = noise(float2(p.x * 5 + sin(p.y * 8 + sound.time * 2), p.y * 3 - sound.time * 2.2));
    c = shine(c, float3(1, 0.36, 0.08) * air * air * 0.55 * smoothstep(-0.5, 0.4, p.y) * (0.3 + sound.level));
    float coil = abs(p.y - 0.37 - 0.05 * sin(p.x * 34)) / (1 + 0.9 * abs(cos(p.x * 34)));
    float heat = 0.35 + 0.9 * sound.bass;
    c = shine(c, float3(1, 0.3, 0.06) * heat * exp(-coil * 24));
    c = over(c, mix(float3(0.7, 0.12, 0.03), float3(1, 0.85, 0.55), clamp(heat, 0.0, 1.0)), edge(coil - 0.009, sound));
    int count = int(min(40.0, sound.aspect * 15));
    for (int i = 0; i < count; i++) {
        float n = float(i), loud = band(sound, random(n + 3));
        float hop = abs(sin(sound.time * (2.2 + random(n) * 1.4) + n * 2.1));
        float2 at = float2((n + 0.5) / float(count) * sound.aspect - sound.aspect * 0.5, -0.38 + 0.1 * random(n + 7) + hop * loud * 0.72);
        float2 q = spin(p - at, random(n + 1) * 3.1 + hop * loud * 3);
        float d = box(q, float2(0.019, 0.075 + 0.04 * random(n + 5)), 0.006);
        float3 fry = mix(float3(0.93, 0.6, 0.16), float3(1, 0.86, 0.45), smoothstep(-0.02, 0.016, q.x));
        c = over(c, float3(0.55, 0.26, 0.05), edge(d - 0.004, sound));
        c = over(c, fry, edge(d, sound));
    }
    return done(c);
}
