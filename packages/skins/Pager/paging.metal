float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float box(float2 p, float2 size, float round) {
    float2 q = abs(p) - size + round;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round;
}
float segment(float2 p, float2 a, float2 b) {
    float2 q = p - a, way = b - a;
    return length(q - way * clamp(metal::dot(q, way) / max(metal::dot(way, way), 0.000001), 0.0, 1.0));
}
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    const float pixel = 0.0185;
    float2 at = (floor(p / pixel) + 0.5) * pixel, q = p - at;
    float t = sound.time, on = 0, soft = 0;
    float2 k = at - float2(0, -0.02);
    float mast = min(segment(k, float2(-0.105, -0.42), float2(0, 0.17)), segment(k, float2(0.105, -0.42), float2(0, 0.17)));
    for (int i = 0; i < 4; i++) {
        float y = -0.38 + 0.14 * float(i), a = (0.17 - y) * 0.178, b = (0.03 - y) * 0.178;
        mast = min(mast, min(segment(k, float2(-a, y), float2(b, y + 0.14)), segment(k, float2(-a, y), float2(a, y))));
    }
    on = max(on, step(mast, pixel * 0.62));
    float2 tip = k - float2(0, 0.2);
    on = max(on, step(length(tip), 0.022 + 0.02 * sound.beat));
    float r = length(tip), lean = abs(tip.y) / max(abs(tip.x), 0.001);
    float2 loud = past(sound, from, 0.07, r * 0.85), mid = past(sound, from, 0.4, r * 0.85);
    float force = tip.x < 0 ? max(loud.x, mid.x) : max(loud.y, mid.y);
    float arc = step(abs(fract(r * 7 - t * 2.2) - 0.5), 0.12 + 0.22 * force) * step(lean, 0.75) * step(0.07, r);
    soft = max(soft, arc * smoothstep(0.12, 0.4, force) * smoothstep(1.35, 0.3, r));
    for (int i = 0; i < 4; i++) {
        float n = float(i), side = i % 2 == 0 ? -1 : 1, hop = sound.levels[i * 4 + 2];
        float2 e = at - float2(side * (0.36 + 0.33 * floor(n / 2)), -0.33 + 0.26 * hop * abs(sin(t * 4 + n)));
        if (abs(e.x) > sound.aspect * 0.5) continue;
        float d = box(e, float2(0.105, 0.066), 0.0), flap = abs(e.y - 0.062 + 0.85 * abs(abs(e.x) - 0.105) - 0.0);
        if (d < 0.0) { soft = 0; on = 0.12; }
        on = max(on, step(abs(d), pixel * 0.52));
        on = max(on, step(abs(e.y - (-0.02 + abs(e.x) * 0.8)), pixel * 0.6) * step(d, 0));
    }
    float power = max(on, soft), d = box(q, float2(pixel * 0.42), 0.002);
    float3 ink = mix(float3(0.36, 0.63, 0.18), float3(0.88, 1, 0.6), power);
    return float4(ink * (0.07 + 0.93 * power) * edge(d, sound), 1);
}
