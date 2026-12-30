float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
float4 shine(float4 under, float3 light) { return float4(under.rgb + max(light, 0.0), under.a); }
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    for (int layer = 0; layer < 3; layer++) {
        float n = float(layer), side = p.x < 0 ? -1 : 1, x = abs(p.x);
        float deep = log(x * 5 + 0.12) * (6 + 3 * n) - sound.time * (0.5 + 0.35 * n), id = floor(deep), inside = fract(deep);
        float seed = id * 3.7 + n * 41 + side * 7, loud = band(sound, random(seed + 1));
        float wide = 0.15 + 0.5 * random(seed + 2), high = (0.07 + x * 0.52) * (0.35 + 1.25 * loud) * (0.75 + 0.5 * random(seed + 4));
        float pick = random(seed + 3);
        float3 ink = pick < 0.3 ? float3(1, 0.97, 0.91) : pick < 0.52 ? float3(1, 0.72, 0.3) : pick < 0.74 ? float3(1, 0.45, 0.38) : pick < 0.88 ? float3(0.38, 0.02, 0.05) : float3(1, 0.5, 0.72);
        float stripe = smoothstep(wide * 0.5, wide * 0.5 - 0.12, abs(inside - 0.5));
        float end = smoothstep(high, high * 0.72, abs(p.y));
        c = over(c, ink, stripe * end * clamp(0.22 + 1.2 * loud, 0.0, 1.0) * smoothstep(0.0, 0.05, x));
    }
    c = shine(c, float3(1, 0.85, 0.7) * (0.2 + 0.8 * sound.beat) * exp(-length(p * float2(1, 0.32)) * 26));
    return done(c);
}
