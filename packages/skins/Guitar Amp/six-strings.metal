float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float2 spin(float2 p, float angle) {
    float c = cos(angle), s = sin(angle);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}
float box(float2 p, float2 size, float round) {
    float2 q = abs(p) - size + round;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round;
}
float segment(float2 p, float2 a, float2 b) {
    float2 q = p - a, way = b - a;
    return length(q - way * clamp(metal::dot(q, way) / max(metal::dot(way, way), 0.000001), 0.0, 1.0));
}
float triangle(float2 p, float2 a, float2 b, float2 c) {
    float near = min(segment(p, a, b), min(segment(p, b, c), segment(p, c, a)));
    float x = (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x);
    float y = (c.x - b.x) * (p.y - b.y) - (c.y - b.y) * (p.x - b.x);
    float z = (a.x - c.x) * (p.y - c.y) - (a.y - c.y) * (p.x - c.x);
    return (x > 0 && y > 0 && z > 0) || (x < 0 && y < 0 && z < 0) ? -near : near;
}
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float t = sound.time, side = sound.aspect * 0.5;
    for (int i = 0; i < 9; i++) {
        float x = -side + sound.aspect * (1 - pow(0.86, float(i))) * 0.96 + 0.03;
        c = over(c, float3(0.55, 0.42, 0.22), edge(box(p - float2(x, 0), float2(0.007, 0.44), 0.004), sound));
        c = over(c, float3(0.98, 0.86, 0.56), edge(box(p - float2(x - 0.002, 0), float2(0.002, 0.44), 0.001), sound));
    }
    for (int i = 0; i < 2; i++) {
        float2 q = p - float2(side - (i == 0 ? 0.22 : 0.52), 0);
        c = over(c, float3(0.11, 0.08, 0.07), edge(box(q, float2(0.065, 0.43), 0.05), sound));
        float2 pole = float2(q.x, abs(fract((q.y + 0.39) / 0.13) - 0.5) * 0.13);
        c = over(c, float3(0.75, 0.76, 0.78), edge(length(float2(pole.x, 0.065 - pole.y)) - 0.02, sound) * step(abs(q.y), 0.41));
    }
    for (int i = 0; i < 6; i++) {
        float n = float(i), y = 0.325 - 0.13 * n, loud = sound.levels[int(n) * 3 + 1];
        float along = (p.x + side) / sound.aspect, body = sin(along * 3.1415927);
        float swing = body * (loud * 0.05 * sin(along * 3.1415927 * (2 + fmod(n, 3.0)) + t * (31 + n * 7)) + 0.055 * loud * wave(sound, fract(along * 0.5 + n * 0.13)));
        float wide = 0.0022 + 0.0009 * n, d = abs(p.y - y - swing) - wide;
        float blur = body * loud * 0.03;
        c = over(c, float3(0.12, 0.05, 0.03), edge(abs(p.y - y - swing + 0.014) - wide, sound) * 0.35);
        c = over(c, float3(0.88, 0.22, 0.12), smoothstep(blur + 0.004, 0.0, abs(p.y - y)) * loud * 0.55);
        float3 steel = n > 2 ? float3(0.85, 0.62, 0.32) : float3(0.93, 0.94, 0.96);
        steel *= n > 2 ? 0.8 + 0.3 * sin(p.x * 420) : 1.0;
        c = over(c, steel, edge(d, sound));
    }
    float2 pick = spin(p - float2(side - 0.37, 0.36 - 0.72 * abs(fract(t * 0.9) * 2 - 1)), 0.35);
    float d = triangle(pick, float2(-0.045, 0.045), float2(0.045, 0.045), float2(0, -0.05)) - 0.018;
    c = over(c, float3(0.35, 0.05, 0.03), edge(d - 0.004, sound));
    c = over(c, mix(float3(0.77, 0.19, 0.11), float3(1, 0.5, 0.36), clamp(0.4 + (pick.y - pick.x) * 6, 0.0, 1.0)), edge(d, sound));
    return done(c);
}
