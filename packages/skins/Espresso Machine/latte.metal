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
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float heart(float2 p, float size) {
    p /= size;
    p.y -= 0.62 * abs(p.x) * (1 - 0.35 * abs(p.x));
    return (length(p * float2(1, 1.1)) - 0.8) * size;
}
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float r = length(p), t = sound.time;
    c = over(c, float3(0.96, 0.9, 0.82), edge(r - 0.485, sound));
    c = over(c, float3(0.82, 0.73, 0.62), edge(abs(r - 0.455) - 0.004, sound));
    float handle = box(spin(p, 0.5) - float2(0.45, 0), float2(0.12, 0.04), 0.035);
    c = over(c, float3(0.68, 0.57, 0.46), edge(min(handle, r - 0.4) - 0.008, sound));
    c = over(c, float3(1, 0.98, 0.94), edge(min(handle, r - 0.4), sound));
    float2 q = p;
    q += 0.012 * float2(sin(p.y * 13 + t * 1.3), cos(p.x * 13 - t));
    float3 crema = mix(float3(0.45, 0.22, 0.09), float3(0.76, 0.46, 0.2), smoothstep(0.36, 0.05, r) * 0.6 + 0.5 * noise(q * 14 + t * 0.2));
    c = over(c, crema, edge(r - 0.355, sound));
    float inside = edge(r - 0.345, sound);
    for (int i = 0; i < 6; i++) {
        float n = float(i), loud = sound.levels[int(n) * 3];
        float size = 0.31 - 0.05 * n + 0.09 * (loud - 0.25);
        float d = heart(q - float2(0, 0.02 + 0.012 * n), max(0.02, size));
        c = over(c, i % 2 == 0 ? float3(1, 0.96, 0.88) : float3(0.6, 0.32, 0.13), edge(d, sound) * inside);
    }
    c = over(c, float3(0.24, 0.11, 0.04), smoothstep(0.03, 0.0, abs(r - 0.357)) * 0.5);
    float side = abs(p.x) - 0.52;
    if (side > 0 && floor(side / 0.13) < floor((sound.aspect * 0.5 - 0.52) / 0.13)) {
        float x = fract(side / 0.13), id = floor(side / 0.13) + (p.x < 0 ? 40.0 : 0.0), loud = band(sound, clamp(side / (sound.aspect * 0.5 - 0.4), 0.0, 1.0));
        float2 bean = spin(float2((x - 0.5) * 0.13, p.y + 0.4 - 0.62 * loud * abs(sin(t * 3 + id))), id + t * loud);
        c = over(c, float3(0.22, 0.1, 0.04), edge(length(bean * float2(1, 1.45)) - 0.05, sound));
        c = over(c, float3(0.46, 0.24, 0.1), edge(length((bean - float2(-0.006, 0.007)) * float2(1, 1.45)) - 0.038, sound));
        c = over(c, float3(0.18, 0.08, 0.03), edge(abs(bean.y - 0.006 * sin(bean.x * 90)) - 0.004, sound) * step(length(bean), 0.045));
    }
    return done(c);
}
