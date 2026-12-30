float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0, 0, 0, 1); }

// Every dot remembers how loud its note was when it left the ground, so nothing has to be stored.
Dot point(uint i, constant Sound &sound, Pictures from) {
    const float gap = 0.034;
    uint way = i % 60, ring = i / 60;
    float age = (float(ring) + fract(sound.time / gap)) * gap;
    float x = 1 - abs(float(way) / 30 - 1);
    float2 value = past(sound, from, 0.03 + x * 0.85, age);
    float level = way < 30 ? value.x : value.y;
    float height = level * 2.5 * age - 1.3 * age * age + 0.01;
    float angle = float(way) / 60 * 6.2831853 + sound.time * 0.35;
    float reach = 0.14 + age * 0.42;
    Dot dot;
    if (height < 0 || level < 0.04) { dot.size = 0; return dot; }
    float turn = sound.time * 0.12;
    dot.place = camera(
        sound, float3(cos(angle) * reach, height - 0.55, sin(angle) * reach),
        float3(sin(turn) * 1.65, 0.6, cos(turn) * 1.65), float3(0, -0.08, 0));
    float3 color = mix(float3(0.1, 0.25, 0.9), float3(0.1, 0.9, 0.5), smoothstep(0.2, 0.5, level));
    color = mix(color, float3(1, 0.6, 0.1), smoothstep(0.5, 0.75, level));
    dot.color = float4(mix(color, float3(1), smoothstep(0.75, 1.0, level)), 1);
    dot.size = sound.height * 0.032 / dot.place.w;
    return dot;
}
