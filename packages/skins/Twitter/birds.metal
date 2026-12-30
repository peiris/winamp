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

float wire(float x, constant Sound &sound) {
    float k = x / (sound.aspect * 0.5);
    return -0.2 + 0.07 * k * k + 0.1 * wave(sound, clamp(k * 0.5 + 0.5, 0.0, 1.0)) * (1 - k * k);
}
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float t = sound.time;
    for (int i = 0; i < 4; i++) {
        float n = float(i), x = (fract(t * (0.012 + 0.006 * n) + random(n)) - 0.5) * (sound.aspect + 0.7);
        float2 q = p - float2(x, 0.33 - 0.14 * random(n + 4));
        float puff = min(length(q) - 0.075, min(length(q - float2(0.095, -0.02)) - 0.056, length(q + float2(0.095, 0.02)) - 0.05));
        puff = max(min(puff, box(q + float2(0, 0.05), float2(0.14, 0.025), 0.02)), -0.076 - q.y);
        c = over(c, float3(0.72, 0.87, 0.95), edge(puff - 0.006, sound));
        c = over(c, float3(1), edge(puff, sound));
    }
    float line = abs(p.y - wire(p.x, sound)) - 0.006;
    c = over(c, float3(0.2, 0.26, 0.31), edge(line, sound));
    int count = int(clamp(sound.aspect * 4.2, 4.0, 14.0));
    for (int i = 0; i < count; i++) {
        float n = float(i), x = (n + 0.5) / float(count) * (sound.aspect - 0.1) - sound.aspect * 0.5 + 0.05;
        float loud = band(sound, (n + 0.5) / float(count)), hop = loud * loud * 0.52 * abs(sin(t * 3.6 + n * 1.3));
        float face = random(n + 2) < 0.5 ? -1 : 1, size = 0.88 + 0.25 * random(n + 8);
        float2 q = (p - float2(x, wire(x, sound) + 0.066 + hop)) * float2(face, 1) / size;
        if (length(q) > 0.2) continue;
        float3 blue = mix(float3(0.06, 0.52, 0.76), float3(0.27, 0.74, 0.93), random(n + 5));
        float tail = triangle(q, float2(-0.05, 0.01), float2(-0.13, 0.035), float2(-0.115, -0.02));
        float body = min(length(q * float2(0.88, 1)) - 0.062, length(q - float2(0.036, 0.055)) - 0.044);
        c = over(c, float3(0.05, 0.3, 0.45), edge(min(tail, body) - 0.005, sound));
        c = over(c, blue * 0.85, edge(tail, sound));
        c = over(c, float3(1, 0.68, 0.12), edge(triangle(q, float2(0.072, 0.068), float2(0.072, 0.04), float2(0.114, 0.05 - 0.01 * loud)), sound));
        c = over(c, blue, edge(body, sound));
        c = over(c, float3(0.93, 0.98, 1), edge(max(length(q - float2(0.022, -0.03)) - 0.045, body + 0.004), sound));
        float flap = hop > 0.02 ? 1.1 * sin(t * 26 + n) : 0.0;
        float2 w = spin(q - float2(-0.004, 0.012), flap - 0.35);
        c = over(c, blue * 0.72, edge(max(length(w - float2(-0.03, 0.022)), length(w - float2(-0.03, -0.022))) - 0.044, sound));
        float2 eye = q - float2(0.048, 0.066);
        c = over(c, float3(1), edge(length(eye) - 0.0135, sound));
        c = over(c, float3(0.05, 0.08, 0.1), edge(length(eye - float2(0.003, 0)) - 0.0075, sound));
        if (hop > 0.05) {
            float2 note = q - float2(0.09, 0.13);
            float d = min(length(note * float2(0.8, 1)) - 0.012, min(segment(note, float2(0.012, 0), float2(0.012, 0.05)), segment(note, float2(0.012, 0.05), float2(0.034, 0.038))) - 0.003);
            c = over(c, float3(0.2, 0.26, 0.31), edge(d, sound));
        }
    }
    return done(c);
}
