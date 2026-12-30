
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }
Dot point(uint i, constant Sound &sound, Pictures from) {
    const uint across = 57;
    uint cell = i / 6, corner = i % 6, column = cell % across, row = cell / across;
    float2 way = float2(corner == 1 || corner == 2 || corner == 4 ? 1 : 0, corner == 2 || corner == 4 || corner == 5 ? 1 : 0);
    const float gap = 0.11;
    float shift = fract(sound.time / gap), x = (float(column) + way.x) / float(across) * 2 - 1, back = float(row) + way.y - 1;
    float age = max(0.0, back + shift) * gap;
    float2 loud = past(sound, from, 0.02 + 0.8 * abs(x), age);
    float high = (x < 0 ? loud.x : loud.y) * (0.95 - 0.35 * abs(x));
    Dot dot;
    dot.place = camera(sound, float3(x * 2.1, high * 1.15 - 0.4, (back + shift) * 0.09 - 1.1), float3(0.4 * sin(sound.time * 0.2), 0.8, -2.15), float3(0, -0.1, 0.4));
    float3 color = mix(float3(0.2, 0.5, 0.0), float3(0.55, 1, 0.05), smoothstep(0.05, 0.4, high));
    dot.color = float4(mix(color, float3(0.95, 1, 0.85), smoothstep(0.45, 0.85, high)), clamp(1.2 - (back + shift) / 34, 0.0, 1.0));
    dot.uv = way;
    return dot;
}
float4 paint(Dot dot, constant Sound &sound, Pictures from) {
    float2 q = min(dot.uv, 1 - dot.uv);
    float line = smoothstep(0.1, 0.02, min(q.x, q.y));
    return float4(dot.color.rgb * (0.16 + 0.95 * line) * (0.35 + 0.65 * dot.color.a), 1);
}
