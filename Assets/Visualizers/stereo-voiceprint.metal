float3 tint(float value) {
    float3 color = mix(float3(0.2, 0.37, 0.35), float3(0.72, 0.24, 0.27), smoothstep(0.2, 0.65, value));
    return mix(color, float3(0.95, 0.95, 0.45), smoothstep(0.55, 0.85, value));
}

float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    if (uv.y < 0.8) {
        bool right = uv.y > 0.4;
        float y = (uv.y - (right ? 0.4 : 0)) / 0.39;
        if (y > 1) return float4(0, 0, 0, 1);
        float2 value = past(sound, from, 1 - y, (1 - uv.x) * 12);
        return float4(tint(right ? value.y : value.x), 1);
    }
    bool right = uv.x > 0.5;
    float x = fract(uv.x * 2) * 1.02, height = (1 - uv.y) / 0.19;
    if (x > 1) return float4(0, 0, 0, 1);
    float2 value = past(sound, from, (floor(x * 96) + 0.5) / 96, 0);
    float level = right ? value.y : value.x;
    bool lit = height < level && fract(x * 96) > 0.2;
    return float4(lit ? tint(0.35 + height * 0.65) : float3(0), 1);
}
