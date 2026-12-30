float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float box(float2 p, float2 size, float round) {
    float2 q = abs(p) - size + round;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round;
}
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    const float shelf = -0.2;
    float t = sound.time;
    for (int i = 5; i >= 0; i--) {
        for (int side = -1; side <= 1; side += 2) {
            if (i == 0 && side == 1) continue;
            float n = float(i), loud = band(sound, clamp(n / 5.5, 0.0, 1.0)), way = float(side);
            float middle = i == 0 ? 0.0 : way * (0.27 + 0.17 * n), wide = i == 0 ? 0.25 : 0.095, lean = i == 0 ? 0.0 : way * 0.2;
            float tall = (i == 0 ? 0.255 : 0.21) + 0.055 * loud;
            if (i == 0) wide = tall;
            float u = (p.x - middle) / wide, high = tall * (1 + lean * u), lift = 0.05 * loud * loud;
            if (abs(u) > 1.03) continue;
            float y = p.y - shelf - lift, v = y / (2 * high);
            float d = max(abs(p.x - middle) - wide, max(-y, y - 2 * high));
            float2 at = float2(u * 0.5 + 0.5, 1 - v);
            float dim = i == 0 ? 1.0 : 0.94 - 0.07 * n;
            float3 art = from.cover.sample(smooth, clamp(at, 0.002, 0.998)).rgb * dim;
            c = over(c, float3(0.35, 0.4, 0.46), edge(d - 0.0035, sound));
            c = over(c, art, edge(d, sound));
            c = over(c, float3(1), edge(d, sound) * 0.16 * step(u * 0.5 + 0.25, v - 0.35) * (i == 0 ? 1.0 : 0.0));
            float below = p.y - shelf + lift, mirror = -below / (2 * high);
            if (below < 0 && mirror < 1) {
                float3 glass = from.cover.sample(smooth, clamp(float2(at.x, 1 - mirror), 0.002, 0.998)).rgb * dim;
                c = over(c, glass, edge(abs(p.x - middle) - wide, sound) * 0.42 * smoothstep(0.55, 0.0, mirror));
            }
        }
    }
    float x = abs(p.x) / (sound.aspect * 0.5), id = floor(p.x / 0.024), loud = band(sound, clamp(abs(id + 0.5) * 0.024 / (sound.aspect * 0.5), 0.0, 1.0));
    float bar = box(float2((fract(p.x / 0.024) - 0.5) * 0.024, p.y + 0.5), float2(0.0085, 0.008 + 0.12 * loud), 0.003);
    c = over(c, mix(float3(0.12, 0.42, 0.88), float3(0.45, 0.75, 1), clamp((p.y + 0.5) * 7, 0.0, 1.0)), edge(bar, sound) * step(x, 0.97));
    return done(c);
}
