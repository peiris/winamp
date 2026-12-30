float noise(float2 p) {
    float2 id = floor(p), at = fract(p);
    at = at * at * (3 - 2 * at);
    float n = id.x + id.y * 57;
    return mix(mix(random(n), random(n + 1), at.x), mix(random(n + 57), random(n + 58), at.x), at.y);
}
float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
float4 shine(float4 under, float3 light) { return float4(under.rgb + max(light, 0.0), under.a); }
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
    float far = length(p - float2(0.3, 0.14)), size = 0.17 + 0.03 * sound.beat;
    c = shine(c, float3(1, 0.48, 0.18) * 0.45 * exp(-max(0.0, far - size) * 7));
    c = over(c, mix(float3(1, 0.48, 0.18), float3(1, 0.77, 0.42), clamp((p.y - 0.0) * 4, 0.0, 1.0)), edge(far - size, sound));
    for (int i = 0; i < 6; i++) {
        float n = float(i), x = p.x + sound.time * (0.05 + 0.03 * n) + n * 1.7;
        float loud = swell(sound, abs(fract(x * 0.32) * 2 - 1));
        float y = 0.06 - n * 0.095 + 0.03 * sin(x * (5 - 0.4 * n) + sound.time) + (0.24 - 0.02 * n) * loud;
        float d = p.y - y;
        float3 water = mix(float3(0.5, 0.84, 1), float3(0.04, 0.2, 0.36), n / 5);
        water *= 0.85 + 0.35 * exp(d * 9);
        c = over(c, water, edge(d, sound));
        float foam = smoothstep(0.024 + 0.02 * loud, 0.0, abs(d + 0.012)) * (0.55 + 0.45 * noise(float2(x * 40, n * 9 + sound.time * 2)));
        c = over(c, float3(0.95, 0.99, 1), foam * 0.9);
    }
    float2 corner = float2(sound.aspect * 0.5 - 0.05, 0.45), q = corner - abs(p);
    float frame = max(-min(q.x, q.y), min(q.x, q.y) - 0.009);
    frame = max(frame, max(q.x, q.y) - 0.09);
    c = over(c, float3(1), edge(frame, sound) * 0.9);
    c = over(c, float3(1, 0.2, 0.15), edge(length(p - float2(-corner.x + 0.05, corner.y - 0.05)) - 0.017, sound) * step(0.4, fract(sound.time)));
    return done(c);
}
