float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
float4 shine(float4 under, float3 light) { return float4(under.rgb + max(light, 0.0), under.a); }
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float t = sound.time;
    float2 bent = p;
    float2 tile = float2(0.075, 0.2);
    float column = floor(p.x / tile.x), fall = t * (0.12 + 0.16 * random(column + 3)) + random(column) * 7;
    float2 cell = float2(column, floor((p.y + fall) / tile.y));
    float seed = random(cell.x * 13 + cell.y * 7);
    float2 q = float2(p.x - (column + 0.3 + 0.4 * seed) * tile.x, (fract((p.y + fall) / tile.y) - 0.35) * tile.y);
    float drop = length(q * float2(1, 0.72)) - 0.003 - 0.0055 * seed;
    if (drop < 0) bent = p - q * 7;
    c = over(c, mix(float3(0.14, 0.12, 0.27), float3(0.33, 0.2, 0.38), clamp(0.5 - bent.y, 0.0, 1.0)), 0.6);
    for (int i = 0; i < 30; i++) {
        float n = float(i), loud = sound.levels[int(random(n + 4) * 19.9)];
        float2 at = float2((random(n) - 0.5) * sound.aspect, -0.38 + 0.62 * random(n + 8) * random(n + 12));
        float size = 0.035 + 0.05 * random(n + 2) + 0.03 * loud, d = length(bent - at) - size;
        float3 ink = color(sound, random(n + 6));
        float disc = clamp(0.5 - d * 70, 0.0, 1.0) * (0.75 + 0.5 * smoothstep(-0.02, 0.0, d));
        c = shine(c, ink * disc * (0.26 + 0.8 * loud));
    }
    float block = floor(bent.x / 0.09), roof = -0.36 + 0.2 * random(block + 50);
    c = over(c, float3(0.09, 0.08, 0.17), edge(bent.y - roof, sound) * 0.94);
    float2 pane = fract(bent / float2(0.0225, 0.032));
    c = over(c, float3(1, 0.75, 0.43), step(bent.y, roof - 0.02) * step(max(abs(pane.x - 0.5), abs(pane.y - 0.5)), 0.27) * step(0.62, random(floor(bent.x / 0.0225) * 5 + floor(bent.y / 0.032) * 11 + floor(t * 0.4))) * 0.9);
    c = over(c, float3(0.8, 0.9, 1), edge(drop, sound) * (0.12 + 0.5 * smoothstep(0.0, 0.012, q.y)));
    float track = max(abs(q.x) - 0.0025, max(q.y - 0.12, -q.y));
    c = over(c, float3(0.75, 0.86, 1), edge(track, sound) * 0.1 * (1 - q.y / 0.12));
    float2 fine = float2(p.x * 46 + p.y * 3, p.y * 3 + t * 5.5);
    float streak = step(0.86, random(floor(fine.x) * 3.1 + floor(fine.y) * 17)) * step(abs(fract(fine.x) - 0.5), 0.06);
    c = over(c, float3(0.75, 0.85, 1), streak * (0.18 + 0.4 * sound.treble));
    float third = sound.aspect / 3, bar = min(abs(p.x - third * 0.5), abs(p.x + third * 0.5)) - 0.012;
    bar = min(min(bar, abs(p.y - 0.12) - 0.01), min(0.482 - abs(p.y), sound.aspect * 0.5 - 0.018 - abs(p.x)));
    c = over(c, float3(0.24, 0.13, 0.1), edge(bar - 0.004, sound));
    c = over(c, float3(0.56, 0.34, 0.24), edge(bar, sound));
    return done(c);
}
