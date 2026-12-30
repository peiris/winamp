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
float4 shine(float4 under, float3 light) { return float4(under.rgb + max(light, 0.0), under.a); }
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float t = sound.time;
    const float pitch = 0.18;
    float row = floor((p.y + 0.45) / pitch), shift = row * 0.047;
    float x = p.x + shift, id = floor(x / pitch), middle = (id + 0.5) * pitch - shift;
    if (row < 0 || row > 4) return done(c);
    float2 at = float2(middle, -0.45 + (row + 0.5) * pitch), q = float2(x - (id + 0.5) * pitch, p.y - at.y);
    float across = clamp(abs(at.x) / (sound.aspect * 0.5), 0.0, 1.0), loud = band(sound, across);
    float push = smoothstep(row / 5.2, row / 5.2 + 0.16, loud + 0.02);
    float age = 1 - sound.beat, ripple = smoothstep(0.16, 0.0, abs(length(at) - age * 1.5)) * sound.beat;
    float power = clamp(0.2 + 0.8 * push + ripple, 0.0, 1.3);
    float3 light = color(sound, fract(uv.x * 0.9 + 0.12 * sin(t * 0.3)));
    light = mix(light, color(sound, clamp(row / 4, 0.0, 1.0)), 0.35);
    c = shine(c, light * power * 0.85 * exp(-max(box(q, float2(pitch * 0.36), 0.02), 0.0) * 24));
    float2 k = q + float2(0, 0.012 * push);
    float skirt = box(k, float2(pitch * 0.445), 0.02), top = box(k - float2(0, 0.012), float2(pitch * 0.33, pitch * 0.32), 0.018);
    c = over(c, float3(0.07, 0.075, 0.1) + light * power * 0.22, edge(skirt, sound));
    c = over(c, light * power, clamp(1 - abs(skirt + 0.002) * sound.height * 0.4, 0.0, 1.0) * 0.85);
    c = over(c, mix(float3(0.13, 0.14, 0.18), float3(0.25, 0.26, 0.32), clamp(0.5 + k.y * 7, 0.0, 1.0)) + light * power * 0.12, edge(top, sound));
    float letter = random(id * 7 + row * 31), glyph = 1;
    float2 g = k - float2(0, 0.014);
    if (letter < 0.25) glyph = abs(length(g) - 0.018) - 0.004;
    else if (letter < 0.5) glyph = min(segment(g, float2(-0.016, -0.02), float2(0, 0.02)), segment(g, float2(0.016, -0.02), float2(0, 0.02))) - 0.004;
    else if (letter < 0.75) glyph = min(segment(g, float2(-0.012, -0.02), float2(-0.012, 0.02)), min(segment(g, float2(-0.012, 0.0), float2(0.014, 0.02)), segment(g, float2(-0.012, 0.0), float2(0.014, -0.02)))) - 0.004;
    else glyph = min(segment(g, float2(-0.017, 0.018), float2(0.017, 0.018)), segment(g, float2(0, 0.018), float2(0, -0.02))) - 0.004;
    c = over(c, mix(light, float3(1), 0.35 + 0.4 * push), edge(glyph, sound) * (0.45 + 0.55 * clamp(power, 0.0, 1.0)));
    return done(c);
}
