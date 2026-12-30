float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
float4 shine(float4 under, float3 light) { return float4(under.rgb + max(light, 0.0), under.a); }
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float arc(float2 p, float r, float wide, float part, float start) {
    float a = fract(atan2(p.x, p.y) / 6.2831853 - start);
    float d = abs(length(p) - r) - wide;
    if (a < part) return d;
    float2 one = r * float2(sin(start * 6.2831853), cos(start * 6.2831853)), two = r * float2(sin((start + part) * 6.2831853), cos((start + part) * 6.2831853));
    return min(length(p - one), length(p - two)) - wide;
}
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float t = sound.time;
    float beatLine = 0, x = abs(p.x) - 0.46;
    if (x > 0) {
        float age = x * 1.25;
        float2 now = past(sound, from, 0.05, age), before = past(sound, from, 0.05, age + 0.07), side = pastWave(sound, from, 0.5, age);
        float jump = (now.x - before.x) * 0.85 + 0.05 * side.x;
        float slope = 1 + 9 * abs(now.x - before.x);
        beatLine = abs(p.y - clamp(jump, -0.42, 0.42)) / slope;
        float fade = smoothstep(sound.aspect * 0.5 - 0.46, 0.0, x);
        c = shine(c, float3(1, 0.3, 0.42) * 0.2 * fade * exp(-beatLine * 50));
        c = over(c, float3(1, 0.42, 0.52), edge(beatLine - 0.005, sound) * fade);
    }
    for (int i = 0; i < 3; i++) {
        float n = float(i), loud = 0, r = 0.42 - 0.098 * n;
        for (int k = 0; k < 6; k++) loud += sound.levels[i * 7 + k] / 6;
        float3 ink = i == 0 ? float3(1, 0.3, 0.42) : i == 1 ? float3(0.71, 0.95, 0.29) : float3(0.31, 0.85, 1);
        float part = clamp(0.06 + 1.35 * loud, 0.02, 0.97), start = t * (0.035 + 0.02 * n), a = fract(atan2(p.x, p.y) / 6.2831853 - start);
        c = over(c, ink * 0.24, edge(abs(length(p) - r) - 0.043, sound));
        float d = arc(p, r, 0.043, part, start);
        c = shine(c, ink * 0.12 * exp(-max(d, 0.0) * 60));
        c = over(c, ink * (0.7 + 0.36 * (a < part ? a / part : 1.0)), edge(d, sound));
        float2 head = r * float2(sin((start + part) * 6.2831853), cos((start + part) * 6.2831853));
        c = over(c, mix(ink, float3(1), 0.55), edge(length(p - head) - 0.027, sound));
    }
    float2 q = p / (0.075 + 0.025 * sound.beat);
    q.y -= 0.62 * abs(q.x) * (1 - 0.35 * abs(q.x));
    float heart = (length(q * float2(1, 1.1)) - 0.8) * 0.075;
    c = shine(c, float3(1, 0.25, 0.38) * (0.2 + 0.6 * sound.beat) * exp(-max(heart, 0.0) * 30) * step(length(p), 0.17));
    c = over(c, float3(1, 0.3, 0.42), edge(heart, sound));
    return done(c);
}
