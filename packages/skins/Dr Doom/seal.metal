float noise(float2 p) {
    float2 id = floor(p), at = fract(p);
    at = at * at * (3 - 2 * at);
    float n = id.x + id.y * 57;
    return mix(mix(random(n), random(n + 1), at.x), mix(random(n + 57), random(n + 58), at.x), at.y);
}
float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float2 spin(float2 p, float angle) {
    float c = cos(angle), s = sin(angle);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}
float box(float2 p, float2 size, float round) {
    float2 q = abs(p) - size + round;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round;
}
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float ring(float r, float at, float wide) { return smoothstep(wide, 0.0, abs(r - at)); }
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float r = length(p), t = sound.time, angle = atan2(p.y, p.x);
    float3 green = float3(0.1, 0.89, 0.5), pale = float3(0.75, 1, 0.85);
    float3 light = green * 0.35 * exp(-abs(r - 0.36) * 9) * (0.4 + sound.level);
    light += pale * (ring(r, 0.45, 0.006) + ring(r, 0.36, 0.005) + ring(r, 0.2, 0.005));
    float turn = angle + t * 0.15, mark = floor(turn / 6.2831853 * 30), inside = abs(fract(turn / 6.2831853 * 30) - 0.5);
    float loud = band(sound, abs(fract(mark / 30) * 2 - 1)), rune = step(0.38, r) * step(r, 0.385 + 0.055 * loud);
    light += mix(green, pale, loud) * rune * smoothstep(0.34, 0.26, inside);
    for (int i = 0; i < 2; i++) {
        float2 q = spin(p, t * (i == 0 ? 0.25 : -0.25));
        float d = 0;
        for (int k = 0; k < 3; k++) {
            float a = float(k) * 2.0943951;
            d = max(d, q.x * cos(a) + q.y * sin(a));
        }
        light += green * smoothstep(0.007, 0.0, abs(d - 0.18)) * 1.1 + green * 0.2 * exp(-abs(d - 0.18) * 40);
    }
    for (int i = 0; i < 7; i++) {
        float n = float(i), beat = floor(t * 5 + n * 0.37), a = random(n * 7 + beat) * 6.2831853;
        float2 way = float2(cos(a), sin(a)), q = float2(p.x * way.x + p.y * way.y, p.y * way.x - p.x * way.y);
        float jag = (noise(float2(q.x * 16, beat + n * 9)) - 0.5) * 0.16 + (noise(float2(q.x * 50, beat - n)) - 0.5) * 0.04;
        float force = band(sound, random(n + 20)) * smoothstep(0.19, 0.24, q.x) * smoothstep(0.55 + 0.7 * sound.level, 0.3, q.x);
        light += mix(green, pale, 0.5) * force * (smoothstep(0.009, 0.0, abs(q.y - jag)) * 1.4 + 0.3 * exp(-abs(q.y - jag) * 45));
    }
    float2 eye = float2(abs(p.x) - 0.062, p.y - 0.02 - 0.18 * (abs(p.x) - 0.062));
    float d = box(eye, float2(0.038, 0.013), 0.005);
    light += pale * (0.5 + sound.beat) * edge(d, sound) + green * (0.5 + sound.beat) * 0.6 * exp(-max(d, 0.0) * 26) * step(r, 0.2);
    for (int i = 0; i < 5; i++) light += green * 0.6 * step(r, 0.17) * edge(box(p - float2((float(i) - 2) * 0.026, -0.075), float2(0.005, 0.035), 0.003), sound);
    return float4(light, 1);
}
