float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    return float4(mix(float3(0.01, 0.01, 0.04), float3(0.03, 0.05, 0.14), uv.y), 1);
}

// Each bar is a box of five sides, two triangles each.
Dot point(uint i, constant Sound &sound, Pictures from) {
    uint box = i / 30, side = i % 30 / 6, corner = i % 6;
    float column = float(box % 24), row = float(box / 24);
    float2 square = float2(corner == 1 || corner == 2 || corner == 4, corner == 2 || corner == 4 || corner == 5);
    float2 value = past(sound, from, 0.02 + column / 23 * 0.92, row * 0.09);
    float level = max(value.x, value.y) * (1 - row * 0.02), height = 0.01 + level * level * 0.95;
    float3 p, face;
    if (side == 0) { p = float3(square.x, 1, square.y); face = float3(0, 1, 0); }
    if (side == 1) { p = float3(square.x, square.y, 0); face = float3(0, 0, -1); }
    if (side == 2) { p = float3(square.x, square.y, 1); face = float3(0, 0, 1); }
    if (side == 3) { p = float3(0, square.y, square.x); face = float3(-1, 0, 0); }
    if (side == 4) { p = float3(1, square.y, square.x); face = float3(1, 0, 0); }
    float3 at = float3((column + p.x * 0.78 - 12) / 12, p.y * height - 0.3, (row + p.z * 0.78 - 7) / 9);
    float turn = 0.55 * sin(sound.time * 0.25);
    Dot dot;
    dot.place = camera(sound, at, float3(sin(turn) * 2.0, 0.85, -cos(turn) * 2.0), float3(0, -0.12, 0));
    float shade = 0.4 + 0.6 * max(0.0, metal::dot(face, normalize(float3(-0.4, 0.8, -0.5))));
    float3 color = hue(0.62 - 0.62 * level * p.y * 1.05);
    dot.color = float4(color * shade * (1 - row * 0.045), 1);
    return dot;
}
