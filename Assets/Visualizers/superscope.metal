float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    float2 shape = float2(sound.aspect, 1), p = (uv - 0.5) * shape;
    float spin = 0.02 * sin(sound.time * 0.17), c = cos(spin), s = sin(spin);
    p = float2(c * p.x - s * p.y, s * p.x + c * p.y) * (0.988 - 0.012 * sound.beat);
    return float4(from.last.sample(smooth, p / shape + 0.5).rgb * 0.94 - 0.002, 1);
}

float2 path(uint line, float x, constant Sound &sound, Pictures from) {
    float t = sound.time * 0.2;
    if (line == 0) {
        float close = smoothstep(0.92, 1.0, x), value = mix(pastWave(sound, from, x, 0).x, pastWave(sound, from, 0, 0).x, close);
        float angle = x * 6.2831853 + t;
        return (0.36 + 0.03 * sound.beat + value * 0.06) * float2(cos(angle), sin(angle));
    }
    float angle = float(line - 1) / 11 * 6.2831853 - t;
    float2 way = float2(cos(angle), sin(angle)), value = past(sound, from, x * 0.9, 0);
    float wobble = pastWave(sound, from, x, 0).y * 0.16 * x + (value.x - value.y) * 0.1;
    float reach = 0.02 + x * (0.3 + 0.35 * past(sound, from, float(line) / 12, 0).x);
    return way * reach + float2(-way.y, way.x) * wobble;
}
Dot point(uint i, constant Sound &sound, Pictures from) {
    uint line = i / 384, part = i % 384 / 6, corner = i % 6;
    bool ahead = corner == 1 || corner == 2 || corner == 4;
    float side = corner == 0 || corner == 1 || corner == 3 ? -1 : 1;
    float2 a = path(line, part / 64.0, sound, from), b = path(line, (part + 1) / 64.0, sound, from);
    float2 way = normalize(b - a + 1e-5), p = (ahead ? b : a) + side * float2(-way.y, way.x) * 0.0022;
    Dot dot;
    dot.place = float4(p.x * 2 / sound.aspect, p.y * 2, 0, 1);
    dot.color = float4(mix(float3(1), hue(sound.time * 0.05 + (line == 0 ? 0.0 : 0.4)), 0.55), 0.55);
    return dot;
}
