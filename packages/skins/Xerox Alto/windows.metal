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
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 pane(float4 c, float2 q, float2 size, constant Sound &sound) {
    float3 ink = float3(0.09, 0.075, 0.06), paper = float3(0.97, 0.955, 0.9);
    c = over(c, ink, edge(box(q - float2(0.012, -0.012), size, 0.0), sound) * 0.75);
    c = over(c, ink, edge(box(q, size, 0.0), sound));
    c = over(c, paper, edge(box(q, size - 0.007, 0.0), sound));
    float2 tab = q - float2(-size.x * 0.45, size.y + 0.026);
    c = over(c, ink, edge(box(tab, float2(size.x * 0.55, 0.027), 0.0), sound));
    c = over(c, paper, edge(max(abs(tab.y) - 0.007, abs(tab.x + size.x * 0.06) - size.x * 0.38), sound) * step(0.3, fract(tab.x * 42)));
    return c;
}
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float t = sound.time, side = sound.aspect * 0.5;
    float3 ink = float3(0.09, 0.075, 0.06);
    float2 size = float2(side * 0.52, 0.27), q = p - float2(-side * 0.42 + 0.02 * sin(t * 0.4), 0.1 + 0.012 * cos(t * 0.5));
    c = pane(c, q, size, sound);
    float at = (q.x + size.x - 0.03) / (size.x * 2 - 0.06) * 20, id = floor(at);
    if (id >= 0 && id < 20) {
        float loud = sound.levels[int(id)], y = (q.y + size.y - 0.03) / (size.y * 2 - 0.07);
        float bar = step(0, y) * step(y, loud) * step(abs(fract(at) - 0.5), 0.36);
        float hatch = fmod(id, 3.0) < 0.5 ? 1.0 : fmod(id, 3.0) < 1.5 ? step(0.5, fract((q.x + q.y) * 62)) : step(0.5, fract(q.y * 55));
        float rim = 1 - step(abs(fract(at) - 0.5), 0.29) * step(y, loud - 0.018);
        c = over(c, ink, bar * max(hatch, rim) * step(box(q, size, 0.0), -0.012));
        c = over(c, ink, step(abs(y - sound.peaks[int(id)] - 0.02), 0.009) * step(abs(fract(at) - 0.5), 0.36) * step(y, 0.98));
    }
    size = float2(side * 0.44, 0.19);
    q = p - float2(side * 0.5 + 0.018 * cos(t * 0.33), -0.22 + 0.012 * sin(t * 0.6));
    c = pane(c, q, size, sound);
    float x = (q.x / size.x) * 0.5 + 0.5;
    if (box(q, size, 0.0) < -0.012) {
        float y = clamp(wave(sound, x) * 0.75, -0.9, 0.9) * size.y;
        c = over(c, ink, step(0.5, fract(q.x * 40)) * edge(abs(q.y) - 0.0015, sound));
        c = over(c, ink, step(min(q.y, y), min(max(q.y, y), 9.0)) * step(abs(q.y), abs(y)) * step(q.y * y, 1.0) * step(0, q.y * y) * step(0.5, fract((q.x - q.y) * 60)));
        c = over(c, ink, edge(abs(q.y - y) - 0.006, sound));
    }
    size = float2(0.155, 0.14);
    q = p - float2(side * 0.36 + 0.02 * sin(t * 0.27 + 2), 0.24 + 0.01 * cos(t * 0.45));
    c = pane(c, q, size, sound);
    if (box(q, size, 0.0) < -0.012) {
        float r = length(q), a = atan2(q.y, q.x) / 6.2831853 + 0.5, loud = band(sound, abs(a * 2 - 1));
        c = over(c, ink, edge(abs(r - 0.05 - 0.065 * loud) - 0.0035, sound));
        c = over(c, ink, step(r, 0.05 + 0.065 * loud) * step(0.5, fract(a * 24)) * step(0.03, r));
        c = over(c, ink, edge(r - 0.018 - 0.012 * sound.beat, sound));
    }
    q = p - float2(side * 0.7 * sin(t * 0.37), 0.32 * sin(t * 0.53 + 1));
    float arrow = min(triangle(q, float2(0, 0), float2(0, -0.075), float2(0.053, -0.053)), segment(q, float2(0.018, -0.045), float2(0.036, -0.085)) - 0.006);
    c = over(c, float3(0.97, 0.955, 0.9), edge(arrow - 0.007, sound));
    c = over(c, ink, edge(arrow, sound));
    return done(c);
}
