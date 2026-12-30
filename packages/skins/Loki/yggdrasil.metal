float noise(float2 p) {
    float2 id = floor(p), at = fract(p);
    at = at * at * (3 - 2 * at);
    float n = id.x + id.y * 57;
    return mix(mix(random(n), random(n + 1), at.x), mix(random(n + 57), random(n + 58), at.x), at.y);
}
float fit(constant Sound &sound) { return min(1.0, sound.aspect / 1.05); }

// The canvas keeps the light of the frames before, which gives the branches their glow.
float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    float2 dot = float2(1.6 / sound.width, 1.6 / sound.height);
    float2 at = uv + float2(0, 0.0012);
    float3 old = from.last.sample(smooth, at + dot * float2(1, 0.4)).rgb + from.last.sample(smooth, at + dot * float2(-0.4, 1)).rgb
        + from.last.sample(smooth, at + dot * float2(-1, -0.4)).rgb + from.last.sample(smooth, at + dot * float2(0.4, -1)).rgb;
    return float4(old * 0.25 * pow(0.78, sound.step * 60), 1);
}

// From -1 at the end of a root, through 0 inside the helmet, to 1 at the end of a branch.
float3 strand(float i, float k, constant Sound &sound, Pictures from) {
    float bough = floor(i / 14), limb = floor(i / 4.6667), far = min(abs(k), 1.0), up = step(0.0, k);
    float seed = bough + 40 * up, twig = i + 300 * up;
    float around = (bough + 0.35 * random(seed + 7)) / 11 * 6.2831853 + 0.09 * sound.time + 2.2 * k;
    around += (random(limb + 90 * up) - 0.5) * 1.7 * smoothstep(0.22, 0.75, far) + (random(twig) - 0.5) * 1.1 * smoothstep(0.5, 1.0, far);
    float reach = mix(0.62, 0.44 + 0.3 * random(seed + 3), up) + 0.16 * (random(limb + 31) - 0.5) * smoothstep(0.3, 1.0, far) + 0.2 * (random(twig + 5) - 0.5) * smoothstep(0.55, 1.0, far);
    float wide = 0.02 + 0.022 * random(i + 11) + reach * pow(far, mix(1.7, 1.9, up));
    float tall = up > 0.5 ? (0.36 + 0.24 * random(seed + 13)) * (1 - pow(1 - far, 1.7)) + 0.12 * (random(twig + 21) - 0.5) * smoothstep(0.4, 1.0, far) - 0.16 * reach * pow(far, 5)
                          : -0.26 * (1 - pow(1 - far, 1.4)) - 0.08 * random(twig + 23) * far;
    float hum = pastWave(sound, from, 0.5 + 0.5 * sin(i * 2.4), far * 0.9).x;
    around += 0.05 * sin(sound.time * 0.7 + bough * 2 + k * 5) * far + 0.16 * hum * far;
    return float3(cos(around) * wide, -0.1 + tall + 0.03 * hum * far, sin(around) * wide);
}
float2 flat(float3 p) { return p.xy * (3.2 / (3.2 + p.z)); }

Dot point(uint n, constant Sound &sound, Pictures from) {
    Dot dot;
    float zoom = fit(sound);
    uint corner = n % 6;
    float2 square = float2(corner == 1 || corner == 2 || corner == 4, corner == 2 || corner == 4 || corner == 5);
    if (n < 64680) {
        float i = float(n / 420), piece = float(n % 420 / 6);
        float k = (piece + square.y) / 70 * 2 - 1, far = abs(k);
        float3 p = strand(i, k, sound, from);
        float2 a = flat(p), way = flat(strand(i, k + 0.012, sound, from)) - a;
        way = normalize(way + 0.000001);
        float pitch = 0.03 + 0.9 * fract(floor(i / 14) * 0.6180339 + 0.02 * fmod(i, 14.0));
        float2 heard = past(sound, from, pitch, far * 1.5);
        float loud = max(heard.x, heard.y);
        loud = smoothstep(0.12, 0.85, loud);
        float near = 0.75 - 0.6 * p.z;
        float thick = (0.0026 + 0.0042 * loud) * (1.25 - 0.75 * far) * near * 3.2;
        a += float2(-way.y, way.x) * thick * (square.x * 2 - 1);
        dot.place = float4(a.x * 2 / sound.aspect * zoom, a.y * 2 * zoom, 0, 1);
        float gold = step(0.72, random(i + 70));
        float3 calm = mix(float3(0.03, 0.42, 0.2), float3(0.42, 0.26, 0.05), gold);
        float3 lit = mix(float3(0.35, 1.5, 0.62), float3(1.5, 1.05, 0.34), gold);
        dot.color = float4(mix(calm * 0.5, lit * mix(0.8, 1.5, far), loud) * near * near, (1 - smoothstep(0.82, 1.0, far)) * sound.step * 60 * 0.4);
        dot.uv = float2(square.x * 2 - 1, 0);
        return dot;
    }
    float i = float((n - 64680) / 6), life = sound.time * (0.05 + 0.07 * random(i + 2)) + random(i), age = fract(life), round = floor(life);
    float seed = random(i + round * 3.7), owner = floor(seed * 154);
    float3 p = strand(owner, 0.72 + 0.27 * random(i + 9), sound, from);
    float drift = age * age;
    p += float3(0.13 * sin(age * 5 + i) * age, -0.34 * drift, 0.1 * cos(age * 4 + i) * age);
    float2 heard = past(sound, from, 0.05 + 0.85 * random(i + 17), 0.0);
    float loud = max(heard.x, heard.y), size = (0.0045 + 0.007 * random(i + 5) + 0.007 * loud) * (0.8 - 0.5 * p.z);
    float turn = i + sound.time * (1 + random(i + 1) * 2);
    float2 leaf = (square * 2 - 1) * float2(size * (0.35 + 0.65 * abs(sin(turn * 1.3))), size * 1.7);
    float2 at = flat(p) + float2(cos(turn) * leaf.x - sin(turn) * leaf.y, sin(turn) * leaf.x + cos(turn) * leaf.y);
    dot.place = float4(at.x * 2 / sound.aspect * zoom, at.y * 2 * zoom, 0, 1);
    float3 tint = mix(float3(0.3, 1.2, 0.5), float3(1.4, 1.0, 0.35), step(0.6, random(i + 33)));
    dot.color = float4(tint * (0.5 + 2.2 * loud), smoothstep(0.0, 0.1, age) * smoothstep(1.0, 0.6, age) * sound.step * 60 * 0.4);
    dot.uv = square * 2 - 1 + float2(4, 0);
    return dot;
}
float4 paint(Dot dot, constant Sound &sound, Pictures from) {
    if (dot.uv.x > 2) {
        float2 at = dot.uv - float2(4, 0);
        float inside = 1 - abs(at.x) - at.y * at.y;
        return float4(dot.color.rgb, dot.color.a * smoothstep(0.0, 0.35, inside));
    }
    float side = abs(dot.uv.x), core = smoothstep(0.36, 0.12, side), halo = pow(1 - side, 2.5);
    return float4(dot.color.rgb * (core + 0.22 * halo) + core * core * dot.color.rgb * dot.color.rgb * 0.25, dot.color.a);
}

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float zoom = fit(sound), t = sound.time;
    float2 p = float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y) / zoom;
    float3 light = from.last.sample(smooth, uv).rgb;
    float2 q = p * float2(2.2, 1.5) + float2(0, -t * 0.12);
    float mist = noise(q + 1.6 * noise(q * 1.7 + t * 0.1)) * 0.65 + noise(q * 3.1 - float2(0, t * 0.2)) * 0.35;
    float hearth = exp(-dot(p + float2(0, 0.16), p + float2(0, 0.16)) * 7);
    light += float3(0.02, 0.3, 0.13) * mist * mist * (0.35 + 0.9 * sound.level) * exp(-dot(p, p) * 2.2);
    light += float3(0.03, 0.42, 0.18) * hearth * (0.35 + 0.65 * sound.bass);
    light = 1 - exp(-light * 1.0);

    float2 at = float2(p.x / 0.548, (0.225 - p.y) / 0.63);
    at.x += 0.5;
    float2 inside = step(abs(at - 0.5), float2(0.5));
    float4 helm = from.images[0].sample(smooth, clamp(at, 0.0, 1.0)) * inside.x * inside.y;
    float grey = dot(helm.rgb, float3(0.3, 0.6, 0.1));
    float sweep = at.x * 0.6 + at.y - fract(t * 0.11) * 4 + 1;
    float3 brass = helm.rgb * (0.72 + 0.3 * sound.level + 0.25 * sound.beat);
    brass += float3(1, 0.92, 0.7) * grey * grey * 0.9 * exp(-sweep * sweep * 90);
    float inner = exp(-dot(p + float2(0, 0.2), p + float2(0, 0.2)) * 16);
    brass += float3(0.02, 0.4, 0.16) * (0.2 + 0.5 * grey) * inner * (0.3 + 0.9 * sound.bass) * helm.a;
    float3 c = light * (1 - helm.a) + brass;

    float2 gem = p - float2(0, 0.225 - 0.63 * 0.58);
    float far = length(gem), pulse = 0.35 + 0.65 * sound.beat;
    c += float3(0.25, 1, 0.5) * pulse * (0.0011 / (far * far + 0.0014));
    c += float3(0.5, 1, 0.7) * pulse * (exp(-abs(gem.y) * 420) * exp(-abs(gem.x) * 17) + exp(-abs(gem.x) * 420) * exp(-abs(gem.y) * 26));
    return float4(c, 1 + helm.a);
}
