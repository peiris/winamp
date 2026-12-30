// The canvas holds one number per pixel, like the 8-bit screens this ran on. finish() looks up its color.
constant float turn = 9;

float2 moved(int kind, float2 p, float t) {
    float r = length(p), angle = atan2(p.y, p.x);
    float spin = 0, zoom = 1;
    if (kind == 0) { spin = 0.018; zoom = 0.982; }
    if (kind == 1) { zoom = 1.018; spin = -0.008; }
    if (kind == 2) { spin = 0.05 * (0.6 - r); zoom = 0.992; }
    if (kind == 3) { zoom = 0.975 + 0.018 * step(0.5, fract(angle * 8 / 6.2831853)); spin = 0.006; }
    if (kind == 4) { p += 0.006 * float2(sin(p.y * 9 + t), cos(p.x * 9 - t)); zoom = 0.996; }
    if (kind == 5) { zoom = 0.95 + 0.06 * smoothstep(0.1, 0.7, r); }
    if (kind == 6) { p.y -= 0.007 * sign(p.y); p.x *= 0.996; }
    if (kind == 7) { spin = 0.03 * sin(r * 14 - t); zoom = 0.99; }
    float c = cos(spin), s = sin(spin);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y) * zoom;
}

float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    float2 shape = float2(sound.aspect, 1), p = (uv - 0.5) * shape;
    float n = floor(sound.time / turn), change = smoothstep(0.0, 0.25, fract(sound.time / turn));
    float2 old = moved(int(random(n - 1) * 8), p, sound.time), now = moved(int(random(n) * 8), p, sound.time);
    float2 at = mix(p, mix(old, now, change), sound.step * 60) / shape + 0.5;
    float2 pixel = 0.7 / float2(sound.width, sound.height);
    float value = from.last.sample(smooth, at).r * 0.6;
    value += (from.last.sample(smooth, at + pixel).r + from.last.sample(smooth, at - pixel).r) * 0.2;
    return float4(max(0.0, value * 0.985 - 0.003), 0, 0, 1);
}

float2 figure(int kind, float x, float value, float t) {
    float angle = x * 6.2831853;
    if (kind == 0) return float2(x * 2 - 1, value * 0.6);
    if (kind == 1) return (0.3 + value * 0.3) * float2(cos(angle), sin(angle));
    if (kind == 2) return float2(value * 0.6, x - 0.5);
    if (kind == 3) return (0.25 + 0.2 * sin(angle * 3 + t) + value * 0.2) * float2(cos(angle), sin(angle));
    if (kind == 4) return float2(0.6 * sin(angle + t * 0.6), 0.35 * sin(angle * 2)) + value * 0.25;
    return float2(x * 2 - 1, (x < 0.5 ? -0.2 : 0.2) + value * 0.5);
}
float2 path(float x, constant Sound &sound, Pictures from) {
    float n = floor(sound.time / 6), change = smoothstep(0.0, 0.4, fract(sound.time / 6));
    float close = smoothstep(0.93, 1.0, x);
    float value = mix(pastWave(sound, from, x, 0).x, pastWave(sound, from, 0, 0).x, close);
    float2 p = mix(
        figure(int(random(n + 40) * 6), x, value, sound.time), figure(int(random(n + 41) * 6), x, value, sound.time), change);
    float t = sound.time * 0.2, c = cos(t), s = sin(t);
    float wide = mix(1.0, sound.aspect, step(1.0, abs(p.x)));
    return float2(c * p.x - s * p.y, s * p.x + c * p.y) * wide + 0.12 * float2(sin(sound.time * 0.31), cos(sound.time * 0.43));
}
Dot point(uint i, constant Sound &sound, Pictures from) {
    uint part = i / 6, corner = i % 6;
    bool ahead = corner == 1 || corner == 2 || corner == 4;
    float side = corner == 0 || corner == 1 || corner == 3 ? -1 : 1;
    float2 a = path(part / 360.0, sound, from), b = path((part + 1) / 360.0, sound, from);
    float2 way = normalize(b - a + 1e-5);
    float2 p = (ahead ? b : a) + side * float2(-way.y, way.x) * 0.0028;
    Dot dot;
    dot.place = float4(p.x * 2 / sound.aspect, p.y * 2, 0, 1);
    dot.color = float4(0.72 + 0.28 * sound.beat, 0, 0, 1);
    return dot;
}

float3 palette(float n, float value) {
    float3 low = hue(random(n + 7)), high = hue(random(n + 7) + 0.25 + 0.4 * random(n + 9));
    if (random(n + 3) > 0.6) value = value < 0.45 ? value : 0.45 + 0.55 * smoothstep(0.45, 0.6, value);
    float3 color = mix(float3(0), low, smoothstep(0.0, 0.4, value));
    color = mix(color, high, smoothstep(0.42, 0.68, value));
    return mix(color, float3(1), smoothstep(0.75, 1.0, value));
}
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float value = from.last.sample(smooth, uv).r;
    float n = floor(sound.time / 7);
    return float4(mix(palette(n, value), palette(n + 1, value), smoothstep(0.6, 1.0, fract(sound.time / 7))), 1);
}
