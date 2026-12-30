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
    float t = sound.time, x = uv.x * sound.aspect, best = -9;
    for (int i = 0; i < 9; i++) {
        float n = float(i), y = -0.42 + 0.105 * n, loud = sound.levels[int(n) * 2 + 1];
        float reach = (0.2 + 0.85 * loud) * sound.aspect * (0.8 + 0.2 * random(n));
        float k = x / max(reach, 0.01);
        float curl = 0.075 * k * sin(x * 5.2 - t * 5 + n * 1.9) + 0.03 * k * sin(x * 13 - t * 9 + n);
        float thick = 0.088 * pow(max(0.0, 1 - k), 0.62) * (1 + 0.25 * sin(x * 9 - t * 8 + n * 3));
        best = max(best, k < 1 ? thick - abs(p.y - y - curl) : -0.2);
    }
    best = max(best, 0.1 - x - 0.03 * sin(p.y * 30 + t * 3));
    float d = -best;
    c = over(c, float3(0.05, 0.05, 0.06), edge(d - 0.016, sound));
    c = over(c, float3(0.89, 0.2, 0.11), edge(d - 0.006, sound));
    c = over(c, float3(1, 0.45, 0.1), smoothstep(-0.004, -0.018, d));
    c = over(c, float3(1, 0.71, 0.18), smoothstep(-0.018, -0.036, d));
    c = over(c, float3(1, 0.95, 0.62), smoothstep(-0.04, -0.07, d));
    for (int i = 0; i < 26; i++) {
        float n = float(i), fly = fract(random(n) + t * (0.25 + 0.4 * random(n + 5)));
        float2 at = float2((fly * 1.15 - 0.5) * sound.aspect, (random(n + 9) - 0.5) * 0.9 + 0.06 * sin(fly * 14 + n));
        float loud = band(sound, random(n + 2));
        c = shine(c, float3(1, 0.62, 0.2) * loud * (1 - fly) * smoothstep(0.012, 0.0, length((p - at) * float2(0.45, 1))) * 1.6);
    }
    return done(c);
}
