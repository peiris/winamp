float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float segment(float2 p, float2 a, float2 b) {
    float2 q = p - a, way = b - a;
    return length(q - way * clamp(metal::dot(q, way) / max(metal::dot(way, way), 0.000001), 0.0, 1.0));
}
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

constant int lit[10] = { 119, 36, 93, 109, 46, 107, 123, 37, 127, 111 };
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    const float2 size = float2(0.118, 0.186);
    float across = floor(sound.aspect * 0.95 / size.x);
    float2 at = float2((p.x - 0.12 * fract((p.y + 0.465) / size.y) * size.y + 0.01) / size.x + across * 0.5, (0.465 - p.y) / size.y), id = floor(at);
    if (id.x < 0 || id.x >= across || id.y < 0 || id.y >= 5) return float4(0, 0, 0, 1);
    float2 loud = past(sound, from, 0.02 + 0.75 * id.x / across, id.y * 0.17);
    float value = clamp(max(loud.x, loud.y) * 1.25, 0.0, 0.999);
    int digit = lit[int(value * 10)];
    float2 q = (fract(at) - 0.5) * size * float2(1, -1);
    float3 light = float3(0);
    for (int i = 0; i < 7; i++) {
        float2 a = float2(0), b = float2(0);
        const float w = 0.032, h = 0.062;
        if (i == 0) { a = float2(-w, h); b = float2(w, h); }
        if (i == 1) { a = float2(-w, h); b = float2(-w, 0); }
        if (i == 2) { a = float2(w, h); b = float2(w, 0); }
        if (i == 3) { a = float2(-w, 0); b = float2(w, 0); }
        if (i == 4) { a = float2(-w, 0); b = float2(-w, -h); }
        if (i == 5) { a = float2(w, 0); b = float2(w, -h); }
        if (i == 6) { a = float2(-w, -h); b = float2(w, -h); }
        float2 inset = normalize(b - a) * 0.009;
        float d = segment(q, a + inset, b - inset), on = float((digit >> i) & 1);
        float power = on * (0.35 + 0.65 * smoothstep(0.05, 0.5, value));
        light += float3(1, 0.15, 0.08) * (0.09 + power) * edge(d - 0.0075, sound) + float3(1, 0.05, 0.02) * power * 0.35 * exp(-d * 75);
        light += float3(1, 0.6, 0.45) * power * edge(d - 0.0028, sound);
    }
    float spot = length(q - float2(0.053, -0.064));
    light += float3(1, 0.15, 0.08) * edge(spot - 0.008, sound) * (id.x == floor(across * 0.5) ? 1.0 : 0.08);
    return float4(light, 1);
}
