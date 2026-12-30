float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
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
float4 shine(float4 under, float3 light) { return float4(under.rgb + max(light, 0.0), under.a); }
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float price(float id, constant Sound &sound, Pictures from) {
    float age = max(0.0, sound.time - id * 0.22);
    float2 low = past(sound, from, 0.06, age), high = past(sound, from, 0.35, age);
    return -0.42 + 0.62 * max(low.x, low.y) + 0.42 * max(high.x, high.y) + 0.05 * sin(id * 0.7);
}
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    const float wide = 0.066;
    for (int i = 0; i < 5; i++) c = over(c, float3(1, 0.86, 0.5), clamp(1 - abs(p.y - (float(i) - 2) * 0.2) * sound.height, 0.0, 1.0) * 0.2);
    float at = sound.time / 0.22 + (p.x - sound.aspect * 0.5 + 0.34) / wide, id = floor(at);
    float2 q = float2((fract(at) - 0.5) * wide, p.y);
    if (id * 0.22 <= sound.time) {
        float open = price(id - 1, sound, from), shut = price(id, sound, from);
        float high = max(open, shut), low = min(open, shut);
        bool up = shut >= open;
        float3 ink = up ? float3(1, 0.82, 0.32) : float3(0.62, 0.35, 0.1);
        float wick = segment(q, float2(0, low - 0.07 * random(id)), float2(0, high + 0.08 * random(id + 5))) - 0.003;
        c = over(c, ink, edge(wick, sound));
        float body = box(q - float2(0, (high + low) * 0.5), float2(wide * 0.36, max(0.008, (high - low) * 0.5)), 0.005);
        c = shine(c, float3(1, 0.7, 0.2) * (up ? 0.35 : 0.1) * exp(-max(body, 0.0) * 50));
        c = over(c, ink * (0.8 + 0.5 * smoothstep(-0.02, 0.02, -q.x)), edge(body, sound));
        float line = mix(price(id - 1, sound, from), shut, fract(at)) + 0.12;
        c = over(c, float3(1, 0.97, 0.85), clamp(1.6 - abs(p.y - line) * sound.height * 0.35, 0.0, 1.0) * 0.85);
    }
    float turn = cos(sound.time * 1.8), thin = max(0.12, abs(turn)), size = 0.125 + 0.03 * sound.beat;
    float2 coin = p - float2(sound.aspect * 0.5 - 0.17, price(floor(sound.time / 0.22), sound, from) * 0.5 + 0.16);
    float d = length(float2(coin.x / thin, coin.y)) - size;
    c = shine(c, float3(1, 0.72, 0.2) * 0.5 * exp(-max(d, 0.0) * 14));
    c = over(c, float3(0.68, 0.4, 0.08), edge(d, sound));
    c = over(c, mix(float3(0.95, 0.63, 0.16), float3(1, 0.93, 0.6), clamp(0.5 + (coin.y - coin.x) * 4, 0.0, 1.0)), edge(d + 0.014, sound));
    float2 mark = float2(coin.x / thin, coin.y);
    float emblem = min(triangle(mark, float2(-0.045, 0.006), float2(0.045, 0.006), float2(0, 0.082)), triangle(mark, float2(-0.045, -0.014), float2(0.045, -0.014), float2(0, -0.08)));
    c = over(c, float3(0.6, 0.33, 0.05), edge(emblem, sound));
    return done(c);
}
