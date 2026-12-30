float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float2 spin(float2 p, float angle) {
    float c = cos(angle), s = sin(angle);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}
float box(float2 p, float2 size, float round) {
    float2 q = abs(p) - size + round;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round;
}
float segment(float2 p, float2 a, float2 b) {
    float2 q = p - a, way = b - a;
    return length(q - way * clamp(metal::dot(q, way) / max(metal::dot(way, way), 0.000001), 0.0, 1.0));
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
    float2 q = spin(p, 0.38) + float2(0.04 * t, 0.012 * t);
    const float block = 0.2;
    float2 id = floor(q / block), k = q - (id + 0.5) * block;
    float seed = id.x * 17 + id.y * 43, loud = band(sound, random(seed)), park = step(0.88, random(seed + 5));
    float d = box(k, float2(block * 0.5 - 0.017), 0.012);
    float3 ink = mix(float3(0.17, 0.19, 0.23), float3(0.25, 0.55, 1), smoothstep(0.2, 0.75, loud));
    ink = mix(ink, float3(0.75, 0.88, 1), smoothstep(0.7, 1.0, loud));
    if (park > 0) ink = float3(0.13, 0.34, 0.26);
    c = over(c, float3(0.42, 0.46, 0.54), 0.92);
    c = over(c, ink, edge(d, sound));
    if (park < 0.5) {
        float2 lot = floor((k + block * 0.5) / (block / 3)), l = k + block * 0.5 - (lot + 0.5) * block / 3;
        float roof = box(l, float2(block / 6 - 0.006 - 0.01 * random(seed + lot.x * 3 + lot.y)), 0.004);
        c = over(c, ink * 1.35 + 0.05, edge(max(roof, d + 0.007), sound) * 0.8);
    }
    for (int axis = 0; axis < 2; axis++) {
        float2 r = axis == 0 ? q : q.yx;
        float lane = floor(r.y / block + 0.5), off = r.y - lane * block, way = fract(lane * 0.5) > 0.25 ? 1 : -1;
        float run = r.x - way * t * (0.22 + 0.12 * random(lane + 9)), car = floor(run / 0.29);
        float2 v = float2((fract(run / 0.29) - 0.3 - 0.4 * random(car * 3 + lane * 11)) * 0.29, off - way * -0.0075);
        float live = step(0.35, random(car * 7 + lane * 5 + float(axis) * 50)), body = box(v, float2(0.0165, 0.0065), 0.003);
        c = over(c, random(car + lane) < 0.6 ? float3(0.05, 0.06, 0.07) : float3(0.98), edge(body, sound) * live);
        float beam = v.x * way;
        c = shine(c, float3(1, 0.93, 0.7) * live * 0.5 * step(0.016, beam) * exp(-(beam - 0.016) * 38) * smoothstep(0.013, 0.0, abs(v.y)));
    }
    float2 corner = float2(-0.3, 0.1), stop = float2(0.5, -0.1);
    corner = (floor((spin(float2(-0.32, -0.12), 0.38) + float2(0.04, 0.012) * t) / block + 0.5)) * block;
    stop = corner + float2(3, 1) * block;
    float route = min(segment(q, corner, float2(stop.x, corner.y)), segment(q, float2(stop.x, corner.y), stop));
    float pulse = 0.5 + 0.5 * sin((q.x + q.y) * 34 - t * 9);
    c = shine(c, float3(0.15, 0.45, 1) * 0.6 * exp(-route * 38) * (0.5 + sound.level));
    c = over(c, mix(float3(0.2, 0.5, 1), float3(0.8, 0.9, 1), pulse * pulse), edge(route - 0.0085, sound));
    for (int i = 0; i < 2; i++) {
        float2 m = q - (i == 0 ? corner : stop);
        float r = length(m), grow = (1 - sound.beat) * 0.2;
        c = over(c, float3(0.4, 0.68, 1), smoothstep(0.008, 0.0, abs(r - grow)) * sound.beat);
        float mark = i == 0 ? r - 0.024 : box(m, float2(0.022), 0.002);
        c = over(c, float3(1), edge(mark - 0.008, sound));
        c = over(c, float3(0.03, 0.03, 0.04), edge(mark, sound));
        c = over(c, float3(1), edge(mark + 0.015, sound));
    }
    return done(c);
}
