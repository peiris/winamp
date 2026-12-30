float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float2 spin(float2 p, float angle) {
    float c = cos(angle), s = sin(angle);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}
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
    float t = sound.time;
    float side = abs(p.x) / (sound.aspect * 0.5);
    float level = 0.02 + 0.05 * sin(p.x * 4 + t * 1.6) + 0.03 * sin(p.x * 9 - t * 2.3) + 0.3 * (swell(sound, side) - 0.25) + 0.03 * wave(sound, uv.x);
    float2 slice = p - float2(sound.aspect * 0.5 - 0.3, 0.12 + 0.1 * sound.bass);
    float r = length(slice), angle = atan2(slice.y, slice.x) + t * 0.2;
    c = over(c, float3(1, 0.68, 0.13), edge(r - 0.2, sound));
    c = over(c, float3(1, 0.95, 0.76), edge(r - 0.178, sound));
    float wedge = abs(fract(angle * 8 / 6.2831853) - 0.5) * r * 0.78;
    c = over(c, float3(1, 0.78, 0.26), edge(max(r - 0.165, 0.007 - wedge), sound) * step(0.02, r));
    float3 drink = mix(float3(1, 0.47, 0.5), float3(1, 0.76, 0.3), clamp((p.y + 0.5) * 1.6, 0.0, 1.0));
    c = over(c, drink, edge(p.y - level, sound) * 0.88);
    for (int i = 0; i < 7; i++) {
        float n = float(i), x = (n + 0.5) / 7 * sound.aspect - sound.aspect * 0.5 + 0.04 * sin(t * 0.7 + n * 2);
        float loud = band(sound, abs(x) / (sound.aspect * 0.5));
        float2 q = spin(p - float2(x, -0.03 + 0.3 * (loud - 0.25) - 0.16 * random(n + 2)), 0.5 * sin(t * 0.9 + n * 1.9) + n);
        float d = box(q, float2(0.085 + 0.02 * random(n)), 0.025);
        c = over(c, float3(0.93, 0.98, 1), edge(d, sound) * (0.34 + 0.4 * smoothstep(-0.03, 0.0, d)));
        c = over(c, float3(1), edge(segment(q, float2(-0.05, 0.02), float2(-0.02, 0.055)) - 0.007, sound) * 0.9);
    }
    for (int i = 0; i < 26; i++) {
        float n = float(i), rise = fract(random(n) + t * (0.1 + 0.16 * random(n + 4)));
        float2 at = float2((random(n + 9) - 0.5) * sound.aspect + 0.012 * sin(t * 4 + n), -0.5 + rise * (level + 0.5));
        float d = length(p - at) - 0.005 - 0.01 * random(n + 6);
        c = over(c, float3(1, 0.97, 0.9), clamp(1 - abs(d) * sound.height * 0.5, 0.0, 1.0) * 0.85);
    }
    float rim = p.y - level;
    c = over(c, float3(1, 0.95, 0.8), clamp(1 - abs(rim) * 130, 0.0, 1.0) * 0.8);
    return done(c);
}
