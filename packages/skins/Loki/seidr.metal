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

float horn(float2 p, float grow) {
    float2 q = float2(abs(p.x) - 0.085, p.y - 0.02);
    float2 middle = float2(0.15, 0.17);
    float2 way = q - middle;
    float along = fract((atan2(way.y, way.x) + 2.35) / 6.2831853), end = 0.62;
    float wide = 0.043 * (1 - along / end) + 0.003;
    return max(abs(length(way * float2(1, 0.86)) - 0.185 * grow) - wide, (along - end) * 0.6);
}
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float t = sound.time;
    float2 q = p * 2.6;
    float2 warp = float2(noise(q + float2(t * 0.35, -t * 0.5)), noise(q + float2(5 - t * 0.3, t * 0.2)));
    float smoke = 0.55 * noise(q * 1.3 + warp * 2.8 - float2(0, t * 0.8)) + 0.3 * noise(q * 2.7 + warp * 2 - float2(0, t * 1.3)) + 0.15 * noise(q * 6 - float2(0, t * 2));
    float loud = band(sound, clamp(abs(p.x) / (sound.aspect * 0.5), 0.0, 1.0));
    float power = smoke * 1.5 + 0.75 * loud - 0.55 - 1.15 * (p.y + 0.18) + 0.2 * sound.beat;
    float3 fire = mix(float3(0.0, 0.18, 0.08), float3(0.1, 0.75, 0.32), smoothstep(0.0, 0.45, power));
    fire = mix(fire, float3(0.56, 1, 0.5), smoothstep(0.4, 0.8, power));
    fire = mix(fire, float3(1, 0.98, 0.76), smoothstep(0.8, 1.25, power));
    c = shine(c, fire * smoothstep(0.0, 0.3, power));
    float2 k = p + float2(0, 0.17);
    float gold = horn(k, 1);
    float brow = max(length(k * float2(1, 0.8)) - 0.16, -0.02 - k.y + 0.55 * abs(k.x));
    float cheek = max(max(length(k * float2(1, 0.7)) - 0.16, 0.06 - abs(k.x)), k.y - 0.02);
    float crest = triangle(k, float2(-0.035, 0.12), float2(0.035, 0.12), float2(0, -0.1));
    gold = min(gold, min(brow, min(cheek, crest)));
    c = over(c, float3(0.12, 0.07, 0.0), edge(gold - 0.009, sound));
    float sheen = 0.5 + 0.5 * sin(k.y * 26 + abs(k.x) * 18 + 1.5 * sin(t * 0.8));
    float3 bright = mix(float3(0.6, 0.38, 0.08), float3(1, 0.9, 0.5), sheen * smoothstep(0.0, -0.02, gold));
    c = over(c, bright, edge(gold, sound));
    c = over(c, float3(0.35, 0.2, 0.02), edge(max(abs(abs(k.x) - 0.035 - 0.2 * max(k.y, 0.0)) - 0.003, abs(k.y - 0.04) - 0.055), sound));
    float2 eye = float2(abs(k.x) - 0.055, k.y + 0.02 - 0.3 * (abs(k.x) - 0.055));
    float gaze = box(eye, float2(0.024, 0.006), 0.004);
    c = over(c, float3(0.75, 1, 0.7), edge(gaze, sound));
    c = shine(c, float3(0.2, 1, 0.4) * (0.3 + 0.7 * sound.beat) * exp(-max(gaze, 0.0) * 42));
    return done(c);
}
