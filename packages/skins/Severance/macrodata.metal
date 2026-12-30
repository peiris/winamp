float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float box(float2 p, float2 size, float round) {
    float2 q = abs(p) - size + round;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round;
}
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

constant int digits[10] = { 31599, 11415, 29671, 29647, 23497, 31183, 31215, 29257, 31727, 31695 };
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float t = sound.time, light = 0, glow = 0;
    const float gap = 0.082;
    float2 cursor = float2(sin(t * 0.31) * cos(t * 0.13 + 1) * sound.aspect * 0.42, 0.08 + 0.26 * sin(t * 0.43 + 2));
    float2 home = floor(p / gap);
    for (int j = 0; j < 9; j++) {
        float2 id = home + float2(j % 3 - 1, j / 3 - 1), middle = (id + 0.5) * gap;
        if (middle.y < -0.24 || middle.y > 0.46 || abs(middle.x) > sound.aspect * 0.5 - 0.03) continue;
        float seed = id.x * 13 + id.y * 71, loud = band(sound, clamp(abs(middle.x) / (sound.aspect * 0.5), 0.0, 1.0));
        float2 far = middle - cursor;
        float near = exp(-metal::dot(far, far) * 26), rise = smoothstep(0.35, 0.8, loud * (0.6 + 0.8 * random(seed + floor(t * 0.5))));
        middle += gap * 0.13 * float2(sin(t * 1.1 + seed), cos(t * 0.9 + seed * 1.7)) * (1 + 2 * near);
        float size = 0.0088 * (0.62 + 1.1 * near * (0.6 + 0.8 * sound.bass) + 0.55 * rise);
        float2 q = (p - middle) / size + float2(1.5, 2.5);
        if (q.x < 0 || q.y < 0 || q.x >= 3 || q.y >= 5) continue;
        int bits = digits[int(random(seed + floor(t * 0.25 + random(seed))) * 9.99)];
        int spot = (int(q.y)) * 3 + 2 - int(q.x);
        light = max(light, float((bits >> spot) & 1) * (0.45 + 0.55 * max(near, rise)));
    }
    float3 result = float3(0.79, 0.96, 0.98) * light;
    float across = (sound.aspect - 0.1) / 5, at = (p.x + sound.aspect * 0.5 - 0.05) / across, bin = floor(at);
    if (bin >= 0 && bin < 5) {
        float2 q = float2((fract(at) - 0.5) * across, p.y + 0.36);
        float loud = 0;
        for (int i = 0; i < 4; i++) loud = max(loud, sound.levels[int(bin) * 4 + i]);
        float wide = across * 0.5 - 0.02, d = box(q, float2(wide, 0.05), 0.0), low = box(q + float2(0, 0.085), float2(wide, 0.022), 0.0);
        result += float3(0.44, 0.87, 0.93) * (edge(abs(d) - 0.002, sound) + edge(abs(low) - 0.002, sound));
        result += float3(0.44, 0.87, 0.93) * 0.62 * edge(max(low + 0.006, q.x + wide - 2 * wide * loud), sound);
        float2 k = q / 0.0105 + float2(3.5, 2.5);
        if (k.y >= 0 && k.y < 5 && k.x >= 0 && k.x < 7 && (k.x < 3 || k.x >= 4)) {
            int figure = k.x < 3 ? 0 : int(bin) + 1, spot = int(k.y) * 3 + 2 - int(k.x < 3 ? k.x : k.x - 4);
            result += float3(0.9, 1, 1) * float((digits[figure] >> spot) & 1);
        }
    }
    result += float3(0.44, 0.87, 0.93) * 0.8 * edge(min(abs(p.y + 0.268), abs(p.y + 0.278)) - 0.0012, sound);
    return float4(result, 1);
}
