float3 heat(float value) {
    float3 color = mix(float3(0.13, 0.12, 0.2), float3(0.85, 0.36, 0.02), smoothstep(0.25, 0.7, value));
    return mix(color, float3(1, 0.95, 0.15), smoothstep(0.55, 0.85, value));
}

float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    float y = (uv.y - 0.1) / 0.8;
    float3 result = float3(0);
    if (y > 0 && y < 1) {
        float2 value = past(sound, from, 1 - y, (1 - uv.x) * 12);
        result = heat(max(value.x, value.y));
    }
    float pixel = 1 / sound.height, value = pastWave(sound, from, uv.x, 0).x;
    float slope = (pastWave(sound, from, uv.x + 0.004, 0).x - value) / 0.004 * 0.25 / sound.aspect;
    float away = abs(uv.y - 0.5 + value * 0.25) / sqrt(1 + slope * slope);
    return float4(mix(result, float3(1), smoothstep(pixel * 2, pixel * 0.6, away)), 1);
}
