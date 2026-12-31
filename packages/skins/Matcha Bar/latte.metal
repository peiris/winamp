float noise(float2 p) {
    float2 id = floor(p), at = fract(p);
    at = at * at * (3 - 2 * at);
    float n = id.x + id.y * 57;
    return mix(mix(random(n), random(n + 1), at.x), mix(random(n + 57), random(n + 58), at.x), at.y);
}
float layers(float around, float deep, constant Sound &sound) {
    float edge = 0.5 + 0.07 * sin(around * 6.2831853 + sound.time * 0.31) + 0.05 * sin(around * 12.566371 - sound.time * 0.43);
    return smoothstep(edge + 0.26, edge - 0.22, deep);
}

// The canvas is the liquid against the glass, unrolled: around it from left to right, and down from the foam.
// It keeps how green each spot is, the height of the foam and how far the straw has gone round.
float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    float4 here = from.last.sample(smooth, uv);
    float want = layers(uv.x, uv.y, sound);
    if (here.w < 2.5) return float4(want, 0, 0.1, 3);
    float dt = min(sound.step, 0.05), turn = 6.2831853;
    float2 flow = float2((0.045 + 0.16 * sound.level) * mix(1.0, 0.12, smoothstep(0.1, 0.85, uv.y)), 0);
    for (int i = 0; i < 8; i++) {
        float n = float(i), across = 1 + floor(n * 0.75), down = 1 + fmod(n * 2, 5.0);
        float size = (0.0032 + 0.0105 * band(sound, (n + 0.5) / 8)) / (1 + 0.3 * n);
        float a = turn * across * uv.x + n * 2.1 + sound.time * (0.22 + 0.09 * n) * (fmod(n, 2.0) < 1 ? 1.0 : -1.0);
        float b = 3.1415927 * down * uv.y;
        flow += size * float2(3.1415927 * down * sin(a) * cos(b), -turn * across * cos(a) * sin(b));
    }
    float way = fract(uv.x - here.z + 0.5) - 0.5, fall = uv.y - 0.4;
    float push = (0.03 + 0.2 * sound.bass + 0.4 * sound.beat) * exp(-way * way * 130 - fall * fall * 11);
    flow += push * float2(-way * fall * 22, 1 - 260 * way * way);
    float2 back = uv - flow * dt;
    float green = from.last.sample(smooth, float2(fract(back.x), clamp(back.y, 0.004, 0.996))).x;
    green += dt * 0.17 * (want - green);
    green += dt * 0.25 * green * (1 - green) * (2 * green - 1);
    float pitch = 0.5 + 0.4 * sin(turn * (uv.x - 0.5)), loud = 0;
    for (int i = -3; i < 4; i++) loud += band(sound, clamp(pitch + 0.05 * float(i), 0.0, 1.0)) / 7;
    return float4(clamp(green, 0.0, 1.0), here.y + (loud - here.y) * min(1.0, dt * 7), fract(here.z + dt * (0.1 + 0.34 * sound.level)), 3);
}

float3 cafe(float2 s, constant Sound &sound) {
    float3 c = mix(float3(0.022, 0.024, 0.021), float3(0.05, 0.046, 0.036), smoothstep(0.35, -0.1, s.y));
    for (int i = 0; i < 26; i++) {
        float n = float(i), far = random(n + 200);
        float2 at = float2((n + 0.5) / 26 * 1.9 - 0.95 + 0.12 * (random(n) - 0.5), -0.13 + 0.34 * random(n + 30) * random(n + 60));
        float size = 0.03 + 0.055 * random(n + 90);
        float2 off = (s - at) * float2(1, far < 0.45 ? 0.42 : 0.94);
        float disc = smoothstep(size * 1.3, size * 0.15, length(off));
        float tone = random(n + 150);
        float3 lamp = tone < 0.6 ? float3(0.6, 0.64, 0.64) : tone < 0.82 ? float3(0.82, 0.6, 0.34) : float3(0.62, 0.38, 0.36);
        c += lamp * disc * (0.1 + 0.85 * band(sound, fract(n * 0.618)) * (0.45 + 0.55 * random(n + 230)));
    }
    float edge = -0.17;
    float near = clamp((edge - s.y) / 0.33, 0.0, 1.0);
    float2 plank = float2(s.x / (0.35 + near), 1 / (near + 0.22));
    float grain = noise(float2(plank.x * 5 + 7, plank.y * 26)) * 0.6 + noise(float2(plank.x * 21, plank.y * 80)) * 0.4;
    float3 wood = mix(float3(0.2, 0.1, 0.035), float3(0.44, 0.25, 0.1), mix(0.5, grain, near));
    wood *= 0.42 + 0.62 * exp(-s.x * s.x * 2.4) * (1 - 0.3 * near);
    float2 glow = (s - float2(0.36, -0.23)) / float2(0.34, 0.07);
    wood += float3(0.2, 0.11, 0.04) * exp(-dot(glow, glow)) * (0.6 + 0.8 * sound.mid) * (0.6 + 0.6 * grain);
    return mix(c, wood, smoothstep(edge + 0.045, edge - 0.045, s.y));
}
float3 drink(float green) {
    float3 c = mix(float3(0.95, 0.93, 0.83), float3(0.81, 0.86, 0.58), smoothstep(0.04, 0.34, green));
    c = mix(c, float3(0.45, 0.62, 0.13), smoothstep(0.26, 0.66, green));
    return mix(c, float3(0.16, 0.34, 0.02), smoothstep(0.52, 1.0, green));
}
float wide(float h) {
    float flare = smoothstep(0.84, 1.0, h);
    float foot = clamp(h / 0.05, 0.0, 1.0);
    return (0.15 + 0.053 * h + 0.017 * flare * flare) * (0.9 + 0.1 * sqrt(foot * (2 - foot)));
}

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float fit = min(1.0, sound.aspect / 0.8);
    float2 s = float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y) * 0.87 / fit + float2(0, 0.005);
    float px = 0.87 / (sound.height * fit), tilt = 0.15, low = -0.4, tall = 0.56;
    float turns = from.last.sample(smooth, float2(0.5, 0.5)).z * 6.2831853;
    float3 c = cafe(s, sound);

    float2 under = (s - float2(0.035, low - 0.012)) / float2(0.25, 0.05);
    c *= 1 - 0.75 * exp(-dot(under, under) * 1.3);
    float2 spill = (s - float2(-0.02, low - 0.05)) / float2(0.17, 0.032);
    c += float3(0.34, 0.36, 0.2) * exp(-dot(spill, spill) * 1.5) * (0.3 + 0.5 * sound.level);

    float h = (s.y - low) / tall, side = 0;
    for (int i = 0; i < 3; i++) {
        float w = wide(clamp(h, 0.0, 1.0));
        side = clamp(s.x / w, -1.0, 1.0);
        h = (s.y - low + tilt * (w * sqrt(1 - side * side) - 0.15)) / tall;
    }
    float w = wide(clamp(h, 0.0, 1.0));
    float inside = smoothstep(px, -px, abs(s.x) - w) * smoothstep(-px, px, h * tall);
    float round = sqrt(max(0.0, 1 - side * side));

    float brim = 0.15 * tilt, rimWide = wide(1.0);
    float2 rim = float2(s.x, s.y - (low + tall + brim)) / float2(rimWide, rimWide * tilt);
    float rimFar = (length(rim) - 1) * rimWide * tilt / max(0.16, length(float2(rim.x * tilt, rim.y)) / max(length(rim), 0.001));
    float body = max(inside * step(h, 1.0), smoothstep(px, -px, rimFar));

    float around = 0.5 + asin(side) / 6.2831853;
    float top = 0.855 + 0.024 * (from.last.sample(smooth, float2(around, 0.5)).y - 0.3);
    float behind = 0.855 + 0.024 * (from.last.sample(smooth, float2(fract(1.5 - around), 0.5)).y - 0.3);
    float foamWide = wide(0.855) * 0.975;
    float2 pool = float2(s.x, s.y - (low + tall * mix(top, behind, clamp(0.5 + (s.y - low - tall * 0.855 - brim) / (2 * foamWide * tilt), 0.0, 1.0)) + brim)) / float2(foamWide, foamWide * tilt);

    if (body > 0) {
        float3 seen = cafe(float2(s.x + side * abs(side) * 0.12, s.y), sound) * float3(0.86, 0.95, 0.78) + float3(0.012, 0.022, 0.004);
        float film = smoothstep(0.52, 0.8, noise(float2(s.x * 26, s.y * 9 + 4))) * smoothstep(1.0, 0.86, h);
        seen = mix(seen, float3(0.3, 0.42, 0.07), 0.3 * film);

        if (h < top) {
            float deep = clamp((top - h) / (top - 0.035), 0.0, 1.0);
            float drift = sound.time * 0.05 + turns * 0.02;
            float bow = 0.05 * sin(around * 14 + deep * 5 + sound.time * 0.2) + 0.16 * (around - 0.5);
            float streak = noise(float2(around * 9 - drift * 6, (deep + bow) * 30 + 2.5 * noise(float2(around * 6 - drift * 3, deep * 6))));
            float fine = noise(float2(around * 16 - drift * 9 + 31, (deep + bow) * 74 + 3 * streak));
            float cloud = noise(float2(around * 8 - drift * 4 + 9, deep * 9 - sound.time * 0.06));
            float green = 0;
            for (int i = 0; i < 4; i++) {
                float n = float(i);
                float2 spot = float2(0.5 + (around - 0.5) * (1 - 0.13 * n), deep + 0.028 * n + 0.034 * (streak - 0.5) * (1 + 0.6 * n) + 0.03 * (cloud - 0.5) * n);
                green += from.last.sample(smooth, float2(spot.x, clamp(spot.y, 0.004, 0.996))).x * (0.4 - 0.1 * n);
            }
            float mixing = green * (1 - green) * 4;
            green += (streak - 0.5) * (0.1 + 0.42 * mixing) + (fine - 0.5) * (0.03 + 0.24 * mixing) + (cloud - 0.5) * (0.06 + 0.22 * mixing);
            green += 0.13 * smoothstep(0.5, 0.95, streak * 0.55 + cloud * 0.55) * smoothstep(0.98, 0.6, deep) * (1 - green);
            green = clamp(green, 0.0, 1.0);
            seen = drink(green);
            for (int i = 0; i < 4; i++) {
                float n = float(i);
                float2 ice = float2(sin(turns * 0.25 + n * 1.7) * 0.72, 0.1 + 0.13 * n + 0.012 * sin(sound.time * 1.3 + n * 2) + 0.02 * sound.bass);
                float2 q = float2((side - ice.x) * 0.19, (deep - ice.y) * 0.46);
                float lean = 0.5 * sin(n * 2.4 + sound.time * 0.2);
                q = float2(q.x * cos(lean) - q.y * sin(lean), q.x * sin(lean) + q.y * cos(lean));
                float2 b = abs(q) - float2(0.026, 0.024);
                float d = length(max(b, 0.0)) + min(max(b.x, b.y), 0.0) - 0.009;
                float clear = 0.55 * smoothstep(0.0, 0.5, green) * (1 - 0.17 * n);
                seen = mix(seen, seen * 1.12 + float3(0.05, 0.07, 0.03), clear * smoothstep(0.003, -0.012, d));
                seen *= 1 - 0.26 * clear * smoothstep(0.004, 0.0, abs(d + 0.002)) * smoothstep(-0.02, 0.03, q.x - q.y);
                seen += 0.1 * clear * smoothstep(0.004, 0.0, abs(d + 0.006)) * smoothstep(0.0, 0.035, q.y - q.x);
            }
            float froth = smoothstep(0.05, 0.012, deep + 0.012 * noise(float2(around * 90, 2)));
            float fizz = noise(float2(around * 330, deep * 260));
            seen = mix(seen, float3(0.6, 0.71, 0.26) * (0.84 + 0.28 * fizz), 0.85 * froth);
            seen *= 0.5 + 0.56 * pow(round, 0.62) + 0.1 * side * -0.8;
            seen *= 1 - 0.3 * smoothstep(0.93, 1.0, deep);
        } else if (length(pool) < 1 || (pool.y < 0 && h < top + 0.04)) {
            float2 whirl = pool;
            float a = -turns + 2.4 * length(pool);
            whirl = float2(cos(a) * pool.x - sin(a) * pool.y, sin(a) * pool.x + cos(a) * pool.y);
            float swirl = noise(whirl * 3.5 + 2 * noise(whirl * 2.2));
            float fizz = noise(whirl * 46) * 0.6 + noise(whirl * 95) * 0.4;
            seen = mix(float3(0.4, 0.55, 0.09), float3(0.68, 0.78, 0.34), smoothstep(0.25, 0.8, swirl)) * (0.76 + 0.36 * fizz);
            seen *= 0.72 + 0.32 * smoothstep(1.0, 0.8, length(pool)) - 0.14 * pool.y;
        }
        c = mix(c, seen, body);
    }

    float back = smoothstep(0.0032 + px, 0.0012, abs(rimFar)) * step(0.0, rim.y);
    c = mix(c, float3(0.5, 0.56, 0.36), 0.5 * back);

    float2 enter = float2(0.5 * cos(turns), 0.55 * sin(turns));
    float2 dip = float2(enter.x * foamWide, low + tall * 0.855 + brim + enter.y * foamWide * tilt);
    float2 grip = float2(0.012 + 0.012 * sin(turns + 0.6), 0.36);
    float2 along = normalize(grip - dip);
    float2 rel = s - dip;
    float up = dot(rel, along), off = rel.x * along.y - rel.y * along.x, thick = 0.0175, reach = (0.415 - dip.y) / along.y;
    float2 ring = float2(rel.x, rel.y / 0.3);
    if (length(pool) < 1 && h >= top) c *= 1 - 0.5 * smoothstep(0.036, 0.016, length(ring - float2(0.006, -0.01)));
    float flat = off / thick, bend = 0.26 * sqrt(max(0.0, 1 - flat * flat)) * thick;
    float stick = smoothstep(px, -px, abs(off) - thick) * smoothstep(-px, px, up + bend) * smoothstep(px, -px, up - reach - bend);
    if (stick > 0) {
        float fiber = noise(float2(off * 420, up * 7)) * 0.65 + noise(float2(off * 900, up * 16)) * 0.35;
        float lit = 0.42 + 0.72 * pow(max(0.0, 1 - (flat + 0.32) * (flat + 0.32) * 0.62), 1.3);
        float3 cane = mix(float3(0.74, 0.58, 0.33), float3(0.95, 0.83, 0.58), fiber) * lit;
        float knot = up - 0.21;
        cane *= 1 - 0.32 * exp(-knot * knot * 90000) + 0.1 * exp(-(knot - 0.006) * (knot - 0.006) * 60000);
        float wet = 0.075 + 0.016 * sin(flat * 2.2 + 1) + 0.02 * sound.bass;
        float dab = noise(float2(off * 260 + 4, up * 150));
        float3 coat = mix(float3(0.34, 0.5, 0.05), float3(0.62, 0.76, 0.2), dab * 0.7 + 0.15) * (lit + 0.08);
        cane = mix(cane, coat, smoothstep(0.003, -0.003, up - wet));
        float2 mouth = float2(flat, (up - reach) / (0.26 * thick));
        float hole = length(mouth);
        if (hole < 1) cane = mix(float3(0.13, 0.08, 0.035), float3(0.93, 0.83, 0.6), smoothstep(0.62, 0.74, hole));
        c = mix(c, cane, stick);
    }

    if (inside > 0 && h < 1) {
        float shell = pow(1 - round, 2.2);
        c = mix(c, c * float3(0.5, 0.56, 0.42), inside * 0.55 * shell);
        float pane = smoothstep(0.035, 0.0, abs(side + 0.56)) * 0.55 + smoothstep(0.014, 0.0, abs(side + 0.43)) * 0.75;
        pane *= smoothstep(0.52, 0.66, h) * smoothstep(0.93, 0.83, h);
        pane += 0.22 * smoothstep(0.09, 0.0, abs(side - 0.74)) * smoothstep(0.1, 0.4, h) * smoothstep(0.95, 0.7, h);
        pane += 0.1 * smoothstep(0.2, 0.0, abs(side + 0.78)) * smoothstep(0.05, 0.3, h) * smoothstep(0.9, 0.5, h);
        c += float3(0.95, 1, 0.88) * pane * inside * (0.55 + 0.4 * sound.level);
        c += float3(0.8, 0.86, 0.66) * inside * 0.5 * smoothstep(0.018, 0.0, abs(1 - abs(side) - 0.014)) * smoothstep(0.0, 0.1, h);
        float base = smoothstep(0.036, 0.026, h);
        c = mix(c, c * 0.62 + float3(0.12, 0.13, 0.09), base * inside);
        c += float3(0.7, 0.74, 0.6) * inside * 0.5 * smoothstep(0.006, 0.0, abs(h - 0.012)) * round;
    }
    float front = smoothstep(0.0036 + px, 0.0014, abs(rimFar)) * step(rim.y, 0.0);
    float shine = 0.35 + 0.65 * exp(-(rim.x + 0.45) * (rim.x + 0.45) * 9) + 0.4 * exp(-(rim.x - 0.7) * (rim.x - 0.7) * 30);
    c = mix(c, float3(0.86, 0.92, 0.72) * shine, 0.75 * front);

    float2 rimmed = abs(uv - 0.5) * 2;
    c *= 1 - 0.45 * pow(max(rimmed.x, rimmed.y), 6.0);
    return float4(c, 2);
}
