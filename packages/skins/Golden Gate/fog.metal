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
    float t = sound.time, sun = length(p - float2(0.0, 0.05)) - 0.19 - 0.03 * sound.beat;
    c = shine(c, float3(1, 0.62, 0.3) * 0.4 * exp(-max(sun, 0.0) * 6));
    c = over(c, mix(float3(1, 0.5, 0.25), float3(1, 0.88, 0.6), clamp((p.y + 0.1) * 3, 0.0, 1.0)), edge(sun, sound));
    float2 hill = float2(p.x, p.y + 0.24 - 0.09 * noise(float2(p.x * 3 + 7, 1)) - 0.05 * noise(float2(p.x * 9, 4)));
    c = over(c, float3(0.42, 0.26, 0.36), edge(hill.y, sound));
    const float tower = 0.52, deck = -0.13;
    float3 orange = float3(0.33, 0.05, 0.05), light = float3(1, 0.72, 0.42);
    float x = abs(p.x), cable = x < tower ? -0.07 + 0.43 * (x / tower) * (x / tower) : 0.36 - 0.72 * (x - tower) + 0.18 * (x - tower) * (x - tower);
    cable += 0.022 * wave(sound, uv.x) * smoothstep(0.0, 0.1, abs(x - tower));
    float id = floor(p.x / 0.042), inside = (fract(p.x / 0.042) - 0.5) * 0.042;
    float loud = band(sound, clamp(abs((id + 0.5) * 0.042) / (sound.aspect * 0.5), 0.0, 1.0));
    float rope = max(abs(inside) - 0.0016, max(p.y - cable, deck - p.y));
    c = over(c, orange, edge(rope, sound));
    float lit = deck + loud * 0.55;
    float glow = max(abs(inside) - 0.006, max(p.y - min(lit, cable), deck - p.y));
    c = over(c, mix(light, float3(1, 0.95, 0.8), clamp((p.y - deck) * 2, 0.0, 1.0)), edge(glow, sound));
    c = over(c, orange, edge(abs(p.y - cable) - 0.006, sound) * step(deck, p.y));
    float2 q = float2(abs(x - tower), p.y);
    float leg = box(q - float2(0.03, -0.03), float2(0.012, 0.42), 0.002);
    for (int i = 0; i < 4; i++) leg = min(leg, box(q - float2(0, 0.35 - 0.13 * float(i)), float2(0.036, 0.013), 0.002));
    c = over(c, mix(orange, float3(0.55, 0.12, 0.08), smoothstep(-0.2, 0.4, p.y)), edge(leg, sound));
    c = over(c, orange * 0.75, edge(box(p - float2(0, deck), float2(sound.aspect, 0.013), 0.001), sound));
    float car = fract(p.x * 1.6 - t * 0.25);
    c = over(c, float3(1, 0.95, 0.7), edge(max(abs(p.y - deck - 0.021) - 0.005, (abs(car - 0.5) - 0.02) / 1.6), sound));
    float fog = 0.6 * noise(float2(p.x * 2.4 - t * 0.22, p.y * 5)) + 0.4 * noise(float2(p.x * 5.5 - t * 0.4, p.y * 9 + 3));
    float height = -0.2 + 0.2 * (fog - 0.4) + 0.16 * sound.mid;
    c = over(c, float3(1, 0.95, 0.92), smoothstep(0.12, -0.16, p.y - height) * (0.55 + 0.45 * fog));
    return done(c);
}
