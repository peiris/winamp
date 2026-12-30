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
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float t = sound.time;
    float3 stones[3] = { float3(-0.3, 0.06, 0.1), float3(0.36, -0.13, 0.075), float3(0.62, 0.2, 0.05) };
    stones[0].x *= sound.aspect * 0.6;
    stones[1].x *= sound.aspect * 0.6;
    stones[2].x *= sound.aspect * 0.6;
    float near = 9;
    int which = 0;
    for (int i = 0; i < 3; i++) {
        float d = length((p - stones[i].xy) * float2(0.85, 1)) - stones[i].z;
        if (d < near) { near = d; which = i; }
    }
    float loud = band(sound, clamp(near * 2.2, 0.0, 1.0)), pull = smoothstep(0.24, 0.16, near);
    float rake = mix(p.y + 0.035 * wave(sound, uv.x) + 0.03 * sin(p.x * 5 + t * 0.4) + 0.035 * band(sound, abs(uv.x * 2 - 1)) * sin(p.x * 16 + t), near - 0.025 * loud * sin(near * 60 - t * 5), step(0.5, pull));
    float line = abs(fract(rake / 0.034) - 0.5) * 2;
    float3 sand = mix(float3(0.72, 0.68, 0.5), float3(0.99, 0.97, 0.86), smoothstep(0.15, 0.85, line));
    sand *= 1 - 0.35 * smoothstep(0.03, 0.0, abs(near - 0.2));
    c = over(c, sand, 1);
    float moss = near - 0.022 - 0.016 * noise(p * 40);
    c = over(c, mix(float3(0.33, 0.47, 0.12), float3(0.72, 0.84, 0.4), noise(p * 70)), edge(moss, sound));
    float2 q = (p - stones[which].xy) / stones[which].z;
    float shade = clamp(0.62 + 0.4 * (q.y - q.x * 0.6) - 0.12 * noise(p * 26), 0.0, 1.0);
    c = over(c, mix(float3(0.2, 0.23, 0.22), float3(0.66, 0.7, 0.66), shade), edge(near, sound));
    for (int i = 0; i < 9; i++) {
        float n = float(i), clock = t * (0.05 + 0.05 * random(n)) + random(n + 3), fall = fract(clock);
        float2 at = float2((random(n + floor(clock) * 7) - 0.5) * sound.aspect + 0.12 * sin(fall * 9 + n), 0.56 - 1.12 * fall);
        float turn = 2.4 * sin(fall * 11 + n) + sound.beat * 0.5;
        float2 leaf = spin(p - at, turn);
        float d = max(length(leaf - float2(0, 0.032)), length(leaf + float2(0, 0.032))) - 0.049;
        c = over(c, float3(0.3, 0.28, 0.16), edge(max(length(leaf - float2(0.012, 0.022)), length(leaf - float2(0.012, -0.042))) - 0.049, sound) * 0.3);
        c = over(c, mix(float3(0.42, 0.58, 0.13), float3(0.74, 0.87, 0.38), step(0, leaf.y)), edge(d, sound));
        c = over(c, float3(0.93, 0.97, 0.75), edge(max(abs(leaf.y) - 0.002, d + 0.004), sound));
    }
    float corner = box(p, float2(sound.aspect * 0.5, 0.5) - 0.012, 0.02);
    c *= edge(corner, sound);
    c = over(c, float3(0.42, 0.26, 0.13), edge(abs(corner + 0.008) - 0.009, sound));
    return done(c);
}
