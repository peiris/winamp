constant float cap = 0.42;

float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

// The key under a spot of the board: its middle, half its width, its number in the row, and its kind.
float4 keyAt(float x, float row) {
    float first = row < 0.5 ? 1.0 : row < 1.5 ? 1.5 : row < 2.5 ? 1.75 : 2.25;
    float count = row < 0.5 ? 12.0 : row < 1.5 ? 12.0 : row < 2.5 ? 11.0 : 10.0;
    if (row > 3.5) {
        if (x < 3.75) { float i = floor(clamp(x / 1.25, 0.0, 2.0)); return float4((i + 0.5) * 1.25, 0.625, i, 2); }
        if (x < 10) return float4(6.875, 3.125, 3, 3);
        float i = floor(clamp((x - 10) / 1.25, 0.0, 3.0));
        return float4(10 + (i + 0.5) * 1.25, 0.625, 4 + i, 2);
    }
    if (x < first) return float4(first / 2, first / 2, 0, 1);
    float last = first + count;
    if (x >= last) return float4((last + 15) / 2, (15 - last) / 2, 20, 1);
    float i = floor(x - first);
    return float4(first + i + 0.5, 0.5, i, 0);
}
float2 press(float4 key, float row, constant Sound &sound, Pictures from) {
    float x = key.x / 15, away = abs(row - 2);
    float2 heard = past(sound, from, 0.03 + 0.85 * x, away * 0.07);
    float2 before = past(sound, from, 0.03 + 0.85 * x, away * 0.07 + 0.05);
    float loud = max(max(heard.x, heard.y), 0.8 * max(before.x, before.y));
    float need = 0.26 + 0.1 * away + 0.2 * random(key.z * 3 + row * 41 + floor(sound.time * 1.6 + random(key.z + row * 9)));
    float down = smoothstep(need, need + 0.16, loud);
    if (key.w > 2.5) down = max(down, smoothstep(0.35, 0.8, sound.beat));
    return float2(down, loud);
}
float keycap(float3 p, float4 key, float down) {
    float y = p.y + down * 0.17;
    float t = clamp(y / cap, 0.0, 1.0), slim = 0.045 + 0.13 * t * (0.6 + 0.4 * t);
    float dish = 0.03 * smoothstep(0.4, 0.0, length(float2(max(abs(p.x - key.x) - (key.y - 0.5), 0.0), p.z)));
    float3 q = abs(float3(p.x - key.x, y - cap / 2, p.z + 0.02 * t)) - float3(key.y - slim, cap / 2, 0.5 - slim) + 0.075;
    float d = length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - 0.075;
    return max(d, y - cap + dish) * 0.8;
}
float board(float3 p) {
    float3 q = abs(p - float3(7.5, -0.2, 2.5)) - float3(8.0, 0.32, 3.0) + 0.3;
    float outer = length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - 0.3;
    float2 w = abs(p.xz - float2(7.5, 2.5)) - float2(7.55, 2.55) + 0.1;
    float well = length(max(w, 0.0)) + min(max(w.x, w.y), 0.0) - 0.1;
    return max(outer, -max(well, -p.y - 0.06));
}
float3 glow(float x, float z, constant Sound &sound) {
    float3 c = hue(0.98 - 0.52 * x / 15 + 0.05 * sin(sound.time * 0.4 + z * 0.4));
    return c * c * 0.8 + c * 0.35;
}
float4 scene(float3 p, constant Sound &sound, Pictures from) {
    float d = board(p), row = clamp(floor(p.z), 0.0, 4.0);
    float4 key = keyAt(clamp(p.x, 0.01, 14.99), row);
    float3 q = float3(p.x, p.y, p.z - row - 0.5);
    float down = press(key, row, sound, from).x;
    float k = keycap(q, key, down);
    float wall = min(0.5 - abs(q.z), key.y - abs(p.x - key.x));
    float bound = wall > 0 && p.y < cap + 0.02 ? max(wall, 0.0) + 0.05 : 9.0;
    if (p.x < 0 || p.x > 15 || p.z < 0 || p.z > 5) bound = 9;
    return float4(min(min(d, k), bound), k < d ? 1.0 : 0.0, d, k);
}

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float t = sound.time, zoom = 1 / min(1.0, sound.aspect / 1.75);
    float2 s = float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y) * zoom;
    float sway = 0.11 * sin(t * 0.21) - 0.02, lean = 0.86 + 0.06 * sin(t * 0.17);
    float3 target = float3(7.5, 0, 3.15);
    float3 ahead = normalize(float3(sin(sway) * cos(lean), -sin(lean), -cos(sway) * cos(lean)));
    float3 right = normalize(cross(ahead, float3(0, 1, 0))), up = cross(right, ahead);
    float3 eye = target - ahead * 22.5;
    float3 ray = normalize(ahead * 2.3 + right * s.x + up * s.y);
    float4 c = float4(0);

    float3 desk = eye + ray * ((-0.6 - eye.y) / ray.y);
    float2 off = max(abs(desk.xz - float2(7.7, 2.8)) - float2(7.2, 2.3), 0.0);
    c.a = 0.6 * exp(-dot(off, off) * 0.9);
    float2 spill = max(abs(desk.xz - float2(7.5, 2.5)) - float2(7.6, 2.6), 0.0);
    c.rgb = glow(clamp(desk.x, 0.0, 15.0), desk.z, sound) * exp(-length(spill) * 1.3) * (0.12 + 0.7 * band(sound, clamp(desk.x / 15, 0.0, 1.0)));

    float far = (0.6 - eye.y) / ray.y, near = 9, found = 0;
    float4 what = float4(0);
    for (int i = 0; i < 96; i++) {
        what = scene(eye + ray * far, sound, from);
        near = min(near, min(what.z, what.w));
        if (what.x < 0.0025) { found = 1; break; }
        far += what.x;
        if (eye.y + ray.y * far < -0.75) break;
    }
    float pixel = zoom * 22.5 / 2.3 / sound.height;
    if (found > 0 || near < pixel) {
        float3 p = eye + ray * far;
        float2 e = float2(0.004, 0);
        float row = clamp(floor(p.z), 0.0, 4.0);
        float4 key = keyAt(clamp(p.x, 0.01, 14.99), row);
        float2 hit = press(key, row, sound, from);
        float3 light = glow(clamp(p.x, 0.0, 15.0), p.z, sound), own = glow(key.x, row + 0.5, sound), ink, n;
        float3 sun = normalize(float3(-0.45, 0.8, -0.3));
        float power = 0.3 + 1.5 * band(sound, clamp(p.x / 15, 0.0, 1.0));
        if (what.y > 0.5) {
            float3 q = float3(p.x, p.y, p.z - row - 0.5);
            n = normalize(float3(keycap(q + e.xyy, key, hit.x) - keycap(q - e.xyy, key, hit.x), keycap(q + e.yxy, key, hit.x) - keycap(q - e.yxy, key, hit.x), keycap(q + e.yyx, key, hit.x) - keycap(q - e.yyx, key, hit.x)));
            float3 base = float3(0.92, 0.88, 0.79), mark = float3(0.13, 0.17, 0.27);
            if (key.w > 0.5) { base = row < 0.5 || row > 3.5 ? float3(0.1, 0.45, 0.43) : float3(0.88, 0.32, 0.2); mark = float3(0.97, 0.95, 0.88); }
            if (key.w > 2.5) base = float3(0.9, 0.34, 0.2);
            float2 at = float2(p.x - key.x, q.z + 0.03);
            float2 cell = float2(-1);
            if (key.w < 0.5) cell = float2(key.z, row);
            else if (key.w < 1.5) {
                float word = key.z < 1 ? (row < 0.5 ? 0.0 : row < 1.5 ? 2.0 : row < 2.5 ? 3.0 : 5.0) : (row < 0.5 ? 1.0 : row < 1.5 ? 1.0 : row < 2.5 ? 4.0 : 5.0);
                if (row > 0.5 && row < 1.5 && key.z > 1) word = 9;
                cell = float2(12 + fmod(word, 4.0), floor(word / 4));
            } else if (key.w < 2.5) {
                float word = key.z < 0.5 || key.z > 6.5 ? 6.0 : key.z < 1.5 || key.z > 5.5 ? 9.0 : key.z > 4.5 ? 8.0 : 7.0;
                cell = float2(12 + fmod(word, 4.0), floor(word / 4));
            }
            float legend = 0;
            float2 spot = at / (key.w < 0.5 ? 0.62 : 0.78) + 0.5;
            if (cell.x >= 0 && n.y > 0.7 && min(spot.x, spot.y) > 0 && max(spot.x, spot.y) < 1)
                legend = from.images[0].sample(smooth, (cell + spot) / float2(16, 4)).a;
            float shade = 0.36 + 0.68 * max(0.0, dot(n, sun)) + 0.1 * n.y;
            float low = clamp((p.y + 0.12) / (cap + 0.1), 0.0, 1.0);
            ink = base * shade * mix(0.42, 1.0, low);
            ink = mix(ink, mark * shade, legend * (1 - hit.x));
            ink += own * hit.x * (0.32 * (1 - legend) * smoothstep(0.55, 0.0, length(at / float2(key.y * 2, 1))) + 1.5 * legend);
            ink += light * power * (1 - low) * (1 - low) * 0.75 * (1 - 0.5 * n.y);
            float3 mirror = reflect(ray, n);
            ink += 0.35 * smoothstep(0.93, 0.99, dot(mirror, normalize(float3(-0.35, 0.85, -0.42)))) * smoothstep(0.3, 0.9, low);
            ink += float3(0.5, 0.55, 0.7) * pow(1 - max(0.0, -dot(ray, n)), 4.0) * 0.4;
        } else {
            n = normalize(float3(board(p + e.xyy) - board(p - e.xyy), board(p + e.yxy) - board(p - e.yxy), board(p + e.yyx) - board(p - e.yyx)));
            bool isWell = p.x > -0.06 && p.x < 15.06 && p.z > -0.06 && p.z < 5.06;
            float3 mirror = reflect(ray, n);
            if (isWell) ink = float3(0.03, 0.035, 0.06) + light * power * 0.95;
            else {
                ink = float3(0.15, 0.2, 0.34) * (0.5 + 0.8 * max(0.0, dot(n, sun))) + 0.3 * pow(max(0.0, dot(mirror, sun)), 18.0);
                ink += float3(0.4, 0.46, 0.62) * pow(1 - max(0.0, -dot(ray, n)), 3.0) * 0.5;
                float strip = smoothstep(0.05, 0.02, abs(p.y + 0.2)) * step(5.2, p.z);
                ink = mix(ink, light * (0.5 + power), strip);
            }
        }
        float cover = found > 0 ? 1.0 : clamp(1 - near / pixel, 0.0, 1.0);
        c = mix(c, float4(ink, 1), cover);
    }
    return float4(c.rgb, 1 + c.a);
}
