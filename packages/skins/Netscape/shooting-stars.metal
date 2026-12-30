float noise(float2 p) {
    float2 id = floor(p), at = fract(p);
    at = at * at * (3 - 2 * at);
    float n = id.x + id.y * 57;
    return mix(mix(random(n), random(n + 1), at.x), mix(random(n + 57), random(n + 58), at.x), at.y);
}
float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float box(float2 p, float2 size, float round) {
    float2 q = abs(p) - size + round;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round;
}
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
    c = over(c, mix(float3(0.02, 0.16, 0.24), float3(0.01, 0.03, 0.1), clamp(p.y + 0.6, 0.0, 1.0)), 1);
    float curtain = noise(float2(p.x * 3 + t * 0.12, 2)), loud = band(sound, abs(fract(p.x * 0.35 + 0.5 + 0.1 * curtain) * 2 - 1));
    float low = -0.16 + 0.1 * curtain, veil = clamp((p.y - low) / (0.06 + 0.62 * loud), 0.0, 1.0);
    c = shine(c, color(sound, clamp(0.95 - veil, 0.0, 1.0)) * smoothstep(0.0, 0.08, veil) * pow(1 - veil, 1.6) * (0.55 + 0.35 * noise(float2(p.x * 34, t))));
    for (int i = 0; i < 46; i++) {
        float n = float(i);
        float2 at = float2((random(n) - 0.5) * sound.aspect, random(n + 60) * 0.72 - 0.22);
        float twinkle = 0.35 + 0.65 * abs(sin(t * (1 + random(n + 3) * 2) + n)) + sound.treble, d = length(p - at);
        c = shine(c, float3(0.9, 0.97, 1) * twinkle * smoothstep(0.0065, 0.001, d));
        if (i < 7) c = shine(c, float3(0.8, 0.95, 1) * 0.6 * twinkle * smoothstep(0.03, 0.0, abs(p.x - at.x) + abs(p.y - at.y) * 8) + float3(0.8, 0.95, 1) * 0.6 * twinkle * smoothstep(0.03, 0.0, abs(p.y - at.y) + abs(p.x - at.x) * 8));
    }
    for (int i = 0; i < 5; i++) {
        float n = float(i), shot = t * 0.55 + n * 0.37, id = floor(shot), fly = fract(shot) * 1.5;
        float2 start = float2((random(id * 3 + n) * 1.2 - 0.3) * sound.aspect, 0.3 + 0.3 * random(id + n * 5)), way = normalize(float2(-1, -0.42));
        float force = 0.35 + max(past(sound, from, 0.06, fract(shot) / 0.55).x, 0.0);
        float2 head = start + way * fly * 0.95, q = p - head;
        float along = -(q.x * way.x + q.y * way.y), off = abs(q.x * way.y - q.y * way.x);
        float tail = step(0, along) * exp(-along * 4.5) * smoothstep(0.011 * exp(-along * 3) + 0.001, 0.0, off);
        c = shine(c, float3(0.75, 0.97, 1) * force * tail * step(fly, 1.4) + float3(1) * force * 0.8 * exp(-length(q) * 75) * step(fly, 1.4));
    }
    float planet = length(p - float2(0, -1.72)) - 1.38;
    c = shine(c, float3(0.15, 0.75, 0.8) * exp(-max(planet, 0.0) * 26) * (0.5 + sound.beat * 0.5));
    c = over(c, mix(float3(0.02, 0.33, 0.36), float3(0.01, 0.08, 0.13), clamp(-planet * 7, 0.0, 1.0)), edge(planet, sound));
    float2 q = p - float2(0, -0.13);
    float letter = min(box(q - float2(-0.1, 0.005), float2(0.021, 0.145), 0.001), box(q - float2(0.1, -0.005), float2(0.021, 0.145), 0.001));
    letter = min(letter, max(abs(q.x + q.y * 0.7) - 0.034, max(abs(q.y) - 0.15, abs(q.x) - 0.121)));
    letter = min(letter, min(box(q - float2(-0.112, 0.143), float2(0.05, 0.01), 0.001), min(box(q - float2(-0.1, -0.143), float2(0.05, 0.01), 0.001), box(q - float2(0.1, 0.143), float2(0.05, 0.01), 0.001))));
    c = shine(c, float3(0.2, 0.85, 0.88) * (0.25 + sound.beat * 0.45) * exp(-max(letter, 0.0) * 22));
    c = over(c, mix(float3(0.45, 0.88, 0.9), float3(1), clamp(0.5 + q.y * 3, 0.0, 1.0)), edge(letter, sound));
    return done(c);
}
