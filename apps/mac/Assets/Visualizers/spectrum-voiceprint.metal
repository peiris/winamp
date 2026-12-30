float3 heat(float value) {
    float3 color = mix(float3(0.11, 0.11, 0.19), float3(0.85, 0.36, 0.02), smoothstep(0.25, 0.7, value));
    return mix(color, float3(1, 0.95, 0.15), smoothstep(0.55, 0.85, value));
}

float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    if (uv.y < 0.78) {
        float line = fract(sound.time / 12), age = fract(line - uv.x);
        if (age * sound.width < 2) return float4(1);
        float2 value = past(sound, from, 1 - uv.y / 0.78, age * 12);
        return float4(heat(max(value.x, value.y)), 1);
    }
    float column = (floor(uv.x * 128) + 0.5) / 128, height = (1 - uv.y) / 0.22;
    float2 value = past(sound, from, column, 0);
    float top = 0;
    for (int i = 0; i < 24; i++) {
        float age = i * 0.04;
        float2 before = past(sound, from, column, age);
        top = max(top, max(before.x, before.y) - age * age * 1.2);
    }
    float level = max(value.x, value.y);
    float3 color = height < level ? mix(float3(0.85, 0, 0.05), float3(1, 0.85, 0), smoothstep(0.35, 1.0, height)) : float3(0);
    if (abs(height - top) * 0.22 * sound.height < 1.2) color = float3(1);
    return float4(color, 1);
}
