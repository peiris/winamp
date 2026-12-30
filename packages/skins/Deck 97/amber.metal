float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float box(float2 p, float2 size, float round) {
    float2 q = abs(p) - size + round;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round;
}
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float3 light = float3(0);
    float wide = sound.aspect * 0.94;
    for (int side = 0; side < 2; side++) {
        float y = side == 0 ? 0.4 : 0.31, loud = 0;
        for (int i = 0; i < 8; i++) {
            float2 value = past(sound, from, 0.05 + 0.1 * float(i), 0);
            loud = max(loud, side == 0 ? value.x : value.y);
        }
        float count = floor(wide / 0.034), at = (p.x + wide * 0.5) / wide * count, id = floor(at);
        if (id < 0 || id >= count) continue;
        float2 q = float2((fract(at) - 0.5) * wide / count, p.y - y);
        float on = step(id / count, loud), d = box(q, float2(wide / count * 0.36, 0.03), 0.004);
        float3 ink = id / count > 0.78 ? float3(1, 0.24, 0.05) : float3(1, 0.62, 0.2);
        light += ink * (0.13 + 0.87 * on) * edge(d, sound) + ink * on * 0.25 * exp(-max(d, 0.0) * 60);
    }
    float count = floor(wide / 0.05), at = (p.x + wide * 0.5) / wide * count, id = floor(at);
    float rows = 15, row = floor((p.y + 0.46) / 0.045);
    if (id >= 0 && id < count && row >= 0 && row < rows) {
        float x = (id + 0.5) / count, loud = band(sound, x), ghost = 0;
        for (int i = 1; i < 9; i++) ghost = max(ghost, past(sound, from, x * 0.85, float(i) * 0.06).x * (1 - 0.1 * float(i)));
        float peak = floor(mix(sound.peaks[int(x * 19)], sound.peaks[min(19, int(x * 19) + 1)], fract(x * 19)) * rows);
        float2 q = float2((fract(at) - 0.5) * wide / count, p.y + 0.46 - (row + 0.5) * 0.045);
        float d = box(q, float2(wide / count * 0.42, 0.014), 0.003);
        float on = max(step(row + 0.5, loud * rows), 0.36 * step(row + 0.5, ghost * rows));
        if (row == peak && peak > 0) on = 1;
        float3 ink = mix(float3(1, 0.69, 0.23), float3(1, 0.32, 0.05), row / rows);
        light += ink * (0.11 + 0.89 * on) * edge(d, sound) + ink * on * 0.22 * exp(-max(d, 0.0) * 70);
    }
    return float4(light, 1);
}
