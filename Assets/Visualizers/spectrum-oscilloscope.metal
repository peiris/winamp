float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    float3 color = float3(0);
    float column = (floor(uv.x * 160) + 0.5) / 160, height = (1 - uv.y) / 0.45;
    float2 value = past(sound, from, column, 0);
    float level = max(value.x, value.y), top = 0;
    for (int i = 0; i < 24; i++) {
        float age = i * 0.04;
        float2 before = past(sound, from, column, age);
        top = max(top, max(before.x, before.y) - age * age * 1.2);
    }
    if (height < level) color = mix(float3(0.8, 0, 0.08), float3(1, 0.85, 0), smoothstep(0.3, 1.0, height));
    if (abs(height - top) * 0.45 * sound.height < 1.2) color = float3(1);

    float pixel = 1 / sound.height, sample = pastWave(sound, from, uv.x, 0).x;
    float slope = (pastWave(sound, from, uv.x + 0.004, 0).x - sample) / 0.004 * 0.3 / sound.aspect;
    float away = abs(uv.y - 0.35 + sample * 0.3) / sqrt(1 + slope * slope);
    return float4(mix(color, float3(1), smoothstep(pixel * 2, pixel * 0.6, away)), 1);
}
