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

float2 pen(float t, constant Sound &sound, Pictures from) {
    float age = max(0.0, sound.time - t);
    float2 loud = past(sound, from, 0.1, age);
    float size = 0.05 + 0.2 * max(loud.x, loud.y), across = fract(t * 0.13);
    float swing = t * 7.5;
    return float2((across - 0.5) * (sound.aspect - 0.24) - size * 0.55 * cos(swing), size * 1.15 * sin(swing) + 0.05 * sin(swing * 0.5) - 0.02);
}
float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float ink = from.last.sample(smooth, uv).r - 0.13 * sound.step, t = sound.time;
    if (fract(t * 0.13) > 0.035) {
        for (int i = 0; i < 3; i++) {
            float a = t - sound.step * float(i) / 3, b = t - sound.step * float(i + 1) / 3;
            ink = max(ink, edge(segment(p, pen(a, sound, from), pen(b, sound, from)) - 0.0115, sound));
        }
    }
    return float4(max(ink, 0.0), 0, 0, 1);
}
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    const float size = 0.0125;
    float2 at = (floor(p / size) + 0.5) * size, spot = float2(at.x / sound.aspect + 0.5, 0.5 - at.y);
    float ink = from.last.sample(smooth, spot).r, d = box(p - at, float2(size * 0.44), 0.001);
    float grid = step(abs(abs(at.y) - 0.3), size * 0.5) * step(0.5, fract(at.x / (size * 6)));
    float bar = step(at.y, -0.485 + 0.16 * band(sound, spot.x)) * step(0.17, fract((at.x + sound.aspect) / (size * 5)));
    float power = max(smoothstep(0.02, 0.35, ink), max(grid * 0.35, bar * 0.6));
    c = over(c, mix(float3(0.55, 0.65, 0.42), float3(0.87, 0.95, 0.74), power), edge(d, sound) * power);
    float2 tip = pen(sound.time, sound, from), up = normalize(float2(0.42, 0.9)), q = p - tip;
    float2 k = float2(q.x * up.y - q.y * up.x, q.x * up.x + q.y * up.y);
    float body = box(k - float2(0, 0.24), float2(0.0155, 0.19), 0.008), nib = triangle(k, float2(0, 0), float2(-0.0155, 0.06), float2(0.0155, 0.06));
    c = over(c, float3(0.08, 0.09, 0.1), edge(min(body, nib) - 0.005, sound));
    c = over(c, mix(float3(0.3, 0.32, 0.36), float3(0.8, 0.83, 0.88), smoothstep(0.014, -0.01, abs(k.x + 0.004))), edge(body, sound));
    c = over(c, float3(0.9, 0.92, 0.95), edge(nib, sound));
    return done(c);
}
