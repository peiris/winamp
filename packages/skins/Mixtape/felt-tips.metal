float noise(float2 p) {
    float2 id = floor(p), at = fract(p);
    at = at * at * (3 - 2 * at);
    float n = id.x + id.y * 57;
    return mix(mix(random(n), random(n + 1), at.x), mix(random(n + 57), random(n + 58), at.x), at.y);
}
float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float2 spin(float2 p, float angle) {
    float c = cos(angle), s = sin(angle);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

constant float3 pens[6] = { float3(0.94, 0.19, 0.54), float3(1, 0.54, 0.12), float3(0.95, 0.72, 0), float3(0.07, 0.65, 0.63), float3(0.18, 0.44, 0.88), float3(0.48, 0.31, 0.84) };
float heart(float2 p) {
    p.y -= 0.62 * abs(p.x) * (1 - 0.35 * abs(p.x));
    return length(p * float2(1, 1.1)) - 0.8;
}
float star(float2 p) {
    float turn = 6.2831853 / 5, a = atan2(p.x, p.y), part = abs(fract(a / turn + 0.5) - 0.5) * turn;
    float2 q = length(p) * float2(sin(part), cos(part));
    return (q.x * 0.809 + (q.y - 0.95) * 0.35) / 0.88;
}
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float shake = floor(sound.time * 6), wide = sound.aspect * 0.95 / 20, column = floor((p.x + sound.aspect * 0.475) / wide);
    for (int j = -1; j <= 1; j++) {
        float n = column + float(j);
        if (n < 0 || n > 19) continue;
        float loud = sound.levels[int(n)], x = p.x + sound.aspect * 0.475 - (n + 0.5) * wide, high = 0.03 + 0.72 * loud, y = p.y + 0.43;
        float jag = 0.006 * (noise(float2(y * 30, n * 7 + shake)) - 0.5) + y * 0.025 * (random(n) - 0.5);
        float zig = (abs(fract(y / 0.058 + random(n)) * 2 - 1) * 2 - 1) * wide * 0.27;
        float d = max(abs(x - zig - jag) * 0.68 - 0.0125, max(y - high - 0.01 * random(n + shake), -y));
        float back = max(abs(x - jag) - wide * 0.38, max(y - high, -y));
        float3 pen = pens[int(n * 6 / 20)];
        c = over(c, mix(pen, float3(1), 0.45), edge(back, sound) * 0.75);
        c = over(c, pen, edge(d, sound));
    }
    float line = p.y + 0.44 + 0.004 * sin(p.x * 23) + 0.004 * (noise(float2(p.x * 9, shake)) - 0.5);
    c = over(c, float3(0.16, 0.2, 0.5), edge(abs(line) - 0.0045, sound) * step(abs(p.x), sound.aspect * 0.48));
    for (int i = 0; i < 6; i++) {
        float n = float(i), at = 1.5 + n * 3.4, loud = band(sound, at / 19);
        float2 q = p - float2(-sound.aspect * 0.475 + (at + 0.5) * wide, min(0.4, -0.29 + 0.72 * loud + 0.03 * abs(sin(sound.time * 5 + n))));
        q = spin(q, 0.35 * sin(sound.time * 2 + n * 2)) / 0.062;
        float d = i % 2 == 0 ? heart(q) * 0.062 : star(q) * 0.062;
        c = over(c, float3(0.6, 0.62, 0.7), edge(d - 0.017, sound) * 0.8);
        c = over(c, float3(1), edge(d - 0.013, sound));
        c = over(c, i % 2 == 0 ? pens[(i * 2) % 6] : float3(1, 0.77, 0.18), edge(d, sound));
        c = over(c, float3(1), edge(length(q - float2(-0.38, 0.34)) * 0.062 - 0.007, sound) * 0.85);
    }
    return done(c);
}
