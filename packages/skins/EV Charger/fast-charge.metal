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
    float t = sound.time, wide = min(0.72, sound.aspect * 0.5 - 0.16);
    float3 green = float3(0.71, 1, 0.23), teal = float3(0.22, 0.78, 0.63);
    float cable = p.y + 0.05 * sin(p.x * 9 + t * 2) * smoothstep(-wide, -wide - 0.2, p.x);
    if (p.x < -wide) {
        float pulse = pow(0.5 + 0.5 * sin(p.x * 40 - t * 14), 3.0);
        c = over(c, float3(0.12, 0.15, 0.16), edge(abs(cable) - 0.026, sound));
        c = over(c, mix(teal, green, pulse) * (0.45 + 0.55 * pulse), edge(abs(cable) - 0.011, sound));
    }
    float shell = box(p, float2(wide, 0.29), 0.07);
    c = shine(c, green * 0.35 * exp(-abs(shell) * 22) * (0.3 + sound.level));
    c = over(c, float3(0.94, 1, 0.9), edge(abs(shell) - 0.011, sound));
    c = over(c, float3(0.94, 1, 0.9), edge(box(p - float2(wide + 0.04, 0), float2(0.02, 0.09), 0.012), sound));
    float at = (p.x + wide - 0.04) / (wide * 2 - 0.08) * 12, id = floor(at);
    if (id >= 0 && id < 12) {
        float cell = (wide * 2 - 0.08) / 12, x = (fract(at) - 0.5) * cell, loud = band(sound, (id + 0.5) / 12);
        float d = box(float2(x, p.y), float2(cell * 0.41, 0.235), 0.02);
        float fill = -0.235 + 0.47 * clamp(0.08 + loud, 0.0, 1.0) + 0.008 * sin(x * 90 + t * 7 + id);
        c = over(c, float3(0.1, 0.2, 0.17), edge(d, sound) * 0.55);
        float3 charge = mix(teal, green, clamp((p.y + 0.2) * 2.4, 0.0, 1.0)) * (0.85 + 0.25 * noise(float2(p.x * 22, p.y * 16 - t * 3)));
        c = over(c, charge, edge(max(d, p.y - fill), sound));
        c = over(c, float3(1), edge(max(d, abs(p.y - fill) - 0.004), sound));
    }
    float2 q = p / (1 + 0.18 * sound.beat);
    float bolt = min(triangle(q, float2(0.05, 0.24), float2(-0.12, -0.03), float2(0.035, -0.03)), triangle(q, float2(-0.05, -0.24), float2(0.12, 0.03), float2(-0.035, 0.03)));
    c = over(c, float3(0.06, 0.12, 0.1), edge(bolt - 0.018, sound));
    c = over(c, float3(1, 1, 0.94), edge(bolt, sound));
    c = shine(c, green * sound.beat * 0.5 * exp(-max(bolt, 0.0) * 16));
    return done(c);
}
