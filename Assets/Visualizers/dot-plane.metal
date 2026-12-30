float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0, 0, 0, 1); }

Dot point(uint i, constant Sound &sound, Pictures from) {
    float x = float(i % 64) / 63, row = float(i / 64) / 63;
    float2 value = past(sound, from, 0.02 + x * 0.9, row * 1.6);
    float level = max(value.x, value.y), height = level * level * (1 - row * 0.55);
    float turn = sound.time * 0.3;
    Dot dot;
    dot.place = camera(
        sound, float3(x * 2 - 1, height * 0.8 - 0.35, 1 - row * 2), float3(sin(turn) * 2.05, 0.95, cos(turn) * 2.05),
        float3(0, -0.1, 0));
    float3 color = mix(float3(0.05, 0.25, 0.35), float3(0.1, 0.85, 0.3), smoothstep(0.05, 0.35, height));
    color = mix(color, float3(1, 0.85, 0.1), smoothstep(0.35, 0.6, height));
    dot.color = float4(mix(color, float3(1, 0.2, 0.1), smoothstep(0.6, 0.9, height)), 1);
    dot.size = sound.height * 0.024 / dot.place.w;
    return dot;
}
