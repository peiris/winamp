float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
float swell(constant Sound &sound, float x) {
    float sum = 0;
    for (int i = -3; i <= 3; i++) sum += band(sound, x + float(i) * 0.03) * (4 - abs(float(i)));
    return sum / 16;
}
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float across = floor(sound.aspect * 0.95 / 0.094), wide = sound.aspect * 0.95 / across;
    float drip = 0.455 - 0.12 * swell(sound, abs(fract(p.x * 0.7 + 0.1) * 2 - 1)) * (0.5 + 0.5 * sin(p.x * 21)) - 0.03 * (0.5 + 0.5 * sin(p.x * 21));
    c = over(c, float3(0.97, 0.9, 0.8), edge(drip - p.y, sound));
    c = over(c, float3(0.8, 0.62, 0.45), edge(abs(p.y - drip) - 0.005, sound));
    float column = floor((p.x + sound.aspect * 0.475) / wide);
    for (int j = -1; j <= 1; j++) {
        float n = column + float(j);
        if (n < 0 || n >= across) continue;
        float loud = band(sound, (n + 0.5) / across), stack = 1 + loud * 7.4, whole = floor(stack);
        float x = (n + 0.5) * wide - sound.aspect * 0.475, row = clamp(floor((p.y + 0.47) / wide), 0.0, whole);
        for (int k = 0; k < 2; k++) {
            float m = k == 0 ? min(row, whole - 1) : whole;
            float hop = k == 0 ? 0.0 : fract(stack) * 0.09 + 0.02 * abs(sin(sound.time * 6 + n));
            float2 q = p - float2(x + 0.006 * sin(m * 2 + n), -0.47 + (m + 0.5) * wide + hop);
            float r = wide * 0.485, d = length(q) - r;
            float light = clamp(1 - length(q - r * float2(-0.3, 0.35)) / (r * 1.5), 0.0, 1.0);
            float3 pearl = mix(float3(0.13, 0.05, 0.02), float3(0.55, 0.28, 0.14), light * light);
            c = over(c, pearl, edge(d, sound));
            c = over(c, float3(1, 0.93, 0.85), edge(length((q - r * float2(-0.32, 0.4)) * float2(1, 1.5)) - r * 0.17, sound) * 0.9);
        }
    }
    return done(c);
}
