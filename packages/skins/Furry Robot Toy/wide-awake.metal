float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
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
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float t = sound.time, r = length(p * float2(0.62, 1)), angle = atan2(p.y, p.x * 0.62) / 6.2831853 + 0.5;
    for (int layer = 0; layer < 4; layer++) {
        float count = 74 + float(layer) * 11, at = angle * count + float(layer) * 0.37, id = floor(at);
        float loud = band(sound, abs(fract(id / count + 0.25) * 2 - 1));
        float reach = 0.5 - 0.065 * float(layer) + 0.3 * (loud - 0.2) + 0.09 * random(id + float(layer) * 100);
        float bend = (fract(at) - 0.5) + 0.35 * sin(r * 12 + t * 2 + id) * r;
        float width = 0.62 * clamp(1 - r / reach, 0.0, 1.0) + 0.1;
        float d = (abs(bend) - width) * r * 6.2831853 / count;
        float pick = random(id * 1.7 + float(layer) * 9);
        float3 fur = pick < 0.45 ? float3(1, 0.31, 0.62) : pick < 0.72 ? float3(1, 0.76, 0.12) : float3(0.49, 0.95, 0.92);
        c = over(c, fur * (0.5 + 0.55 * r / reach + 0.05 * float(layer)), edge(max(d, r - reach), sound));
    }
    float blink = smoothstep(0.03, 0.0, abs(fract(t * 0.27) - 0.5)) , squint = clamp(blink + 0.35 * sound.beat, 0.0, 1.0);
    float2 look = 0.028 * float2(sin(t * 0.9), cos(t * 1.3));
    float2 q = float2(abs(p.x) - 0.165, p.y - 0.05);
    float d = length(q) - 0.145;
    c = over(c, float3(0.3, 0.07, 0.2), edge(d - 0.022, sound));
    c = over(c, float3(1), edge(d, sound));
    float2 iris = float2(p.x - (p.x < 0 ? -0.165 : 0.165), p.y - 0.05) - look;
    c = over(c, mix(float3(0.06, 0.55, 0.7), float3(0.49, 0.95, 0.92), clamp(0.5 - iris.y * 6, 0.0, 1.0)), edge(length(iris) - 0.086, sound));
    c = over(c, float3(0.05, 0.03, 0.08), edge(length(iris) - 0.045 - 0.03 * sound.bass, sound));
    c = over(c, float3(1), edge(length(iris - float2(-0.03, 0.035)) - 0.019, sound));
    float lid = 0.05 + 0.15 - squint * 0.3;
    c = over(c, float3(0.93, 0.22, 0.54), edge(max(d - 0.004, lid - p.y), sound));
    float open = 0.035 + 0.12 * sound.level;
    c = over(c, float3(0.5, 0.06, 0.14), edge(triangle(p, float2(-0.06, -0.12), float2(0.06, -0.12), float2(0, -0.16 - open)), sound));
    c = over(c, float3(1, 0.62, 0.05), edge(triangle(p, float2(-0.075, -0.1), float2(0.075, -0.1), float2(0, -0.185)) - 0.012, sound));
    c = over(c, float3(1, 0.84, 0.35), edge(segment(p, float2(-0.05, -0.105), float2(0.04, -0.105)) - 0.006, sound));
    return done(c);
}
