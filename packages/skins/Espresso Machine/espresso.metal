float noise(float2 p) {
    float2 id = floor(p), at = fract(p);
    at = at * at * (3 - 2 * at);
    float n = id.x + id.y * 57;
    return mix(mix(random(n), random(n + 1), at.x), mix(random(n + 57), random(n + 58), at.x), at.y);
}
float cloud(float2 p) { return 0.55 * noise(p) + 0.3 * noise(p * 2.1 + 7) + 0.15 * noise(p * 4.3 + 3); }
float2 turned(float2 p, float angle) {
    float c = cos(angle), s = sin(angle);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}
float3 studio(float3 d) {
    float3 c = mix(float3(0.2, 0.21, 0.225), float3(0.74, 0.77, 0.81), smoothstep(-0.7, 0.7, d.y));
    c += float3(1.5, 1.5, 1.45) * smoothstep(0.1, 0.02, abs(d.x + 0.62) - 0.13) * smoothstep(-0.5, 0.0, d.y);
    c += float3(0.9, 0.93, 1.0) * smoothstep(0.06, 0.01, abs(d.x - 0.74) - 0.05) * smoothstep(-0.6, 0.1, d.y);
    return c * (0.6 + 0.4 * smoothstep(0.0, 0.16, abs(d.y + 0.08)));
}
float filled(constant Sound &sound) {
    float done = sound.duration > 1 ? clamp(sound.position / sound.duration, 0.0, 1.0) : 0.6;
    return mix(-0.3, 0.2, done);
}
float wide(float y) { return 0.47 + 0.13 * (y + 1) + 0.05 * (y + 1) * (y + 1) * 0.5; }

// The glass as a solid, the coffee in it, and the metal with the two streams.
float glass(float3 p) {
    float r = length(p.xz), side = (r - wide(p.y)) * 0.96;
    float2 q = float2(side, abs(p.y + 0.35) - 0.76) + 0.05;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.05;
}
float coffee(float3 p, float top, constant Sound &sound) {
    float r = length(p.xz);
    float2 q = float2((r - wide(p.y) + 0.062) * 0.96, abs(p.y - (top - 0.93) * 0.5) - (top + 0.93) * 0.5) + 0.05;
    float flat = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.05;
    float swell = 0.035 * wave(sound, clamp(0.5 + p.x * 0.85, 0.0, 1.0)) * smoothstep(0.5, 0.1, r) + 0.012 * sound.level * sin(r * 34 - sound.time * 16) * smoothstep(0.5, 0.2, r);
    return max(flat, p.y - top + 0.008 - swell) * 0.8;
}
float capsule(float3 p, float3 a, float3 b, float r) {
    float3 q = p - a, way = b - a;
    return length(q - way * clamp(dot(q, way) / dot(way, way), 0.0, 1.0)) - r;
}
float metalwork(float3 p) {
    float r = length(p.xz);
    float2 q = abs(float2(r, p.y - 1.44)) - float2(0.62, 0.13) + 0.03;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.03;
    float2 e = abs(float2(r, p.y - 1.28)) - float2(0.5, 0.06) + 0.03;
    d = min(d, length(max(e, 0.0)) + min(max(e.x, e.y), 0.0) - 0.03);
    float3 m = float3(abs(p.x), p.y, p.z);
    float arm = min(capsule(m, float3(0, 1.17, 0), float3(0.17, 1.09, 0), 0.075), capsule(m, float3(0.17, 1.09, 0), float3(0.2, 0.9, 0), 0.066));
    float h = clamp(0.5 + 0.5 * (arm - d) / 0.06, 0.0, 1.0);
    d = mix(arm, d, h) - 0.06 * h * (1 - h);
    float bore = length(m.xz - float2(0.2, 0)) - 0.045;
    return max(d, -max(bore, p.y - 0.95));
}
float stream(float3 p, float top, constant Sound &sound, Pictures from) {
    float3 m = float3(p.x, p.y, p.z);
    float which = sign(p.x);
    float fall = 0.95 - p.y;
    float pulse = pastWave(sound, from, 0.5 + 0.2 * which, fall * 0.22).x;
    float x = which * (0.2 - 0.035 * fall) + 0.012 * sin(fall * 7 - sound.time * 6 + which) * fall;
    float r = 0.03 + 0.02 * exp(-fall * 6) + 0.014 * pulse + 0.004 * sin(fall * 26 - sound.time * 22 + which);
    float d = length(float2(m.x - x, m.z)) - max(r, 0.012);
    return max(d, max(p.y - 0.94, top - 0.05 - p.y)) * 0.75;
}

float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float3 crema(float2 p, float t) {
    float r = length(p);
    float2 q = turned(p, 1.1 * r + t * 0.15);
    float warp = cloud(q * 4 + float2(0, t * 0.15));
    float stripes = cloud(q * float2(5, 9) + warp * 3.4);
    float3 c = mix(float3(0.36, 0.15, 0.045), float3(0.83, 0.54, 0.25), smoothstep(0.28, 0.66, stripes));
    return mix(c, float3(0.95, 0.74, 0.45), smoothstep(0.62, 0.8, stripes) * 0.6);
}
float3 body(float3 p, float3 n, float top, constant Sound &sound) {
    float t = sound.time, r = length(p.xz);
    float3 sun = normalize(float3(-0.5, 0.75, -0.55));
    if (n.y > 0.55 && p.y > top - 0.12) {
        float3 c = crema(p.xz * 2, t);
        for (int i = 0; i < 2; i++) {
            float d = length(p.xz - float2((i == 0 ? -1.0 : 1.0) * (0.2 - 0.035 * (0.95 - top)), 0));
            c = mix(c, float3(0.93, 0.68, 0.36), (0.55 + 0.35 * sin(d * 70 - t * 18)) * smoothstep(0.17, 0.03, d));
        }
        return c * (0.72 + 0.4 * max(0.0, dot(n, sun))) * mix(1.0, 0.72, smoothstep(0.34, 0.5, r));
    }
    float depth = top - p.y, side = p.x / max(wide(p.y) - 0.06, 0.1);
    float loud = band(sound, abs(side) * 0.85);
    float2 q = float2(asin(clamp(side, -1.0, 1.0)) * 1.7, p.y * 1.25);
    float2 warp = float2(cloud(q * 2.3 + float2(t * 0.1, t * 0.3)), cloud(q * 2.1 + float2(9 - t * 0.07, t * 0.36)));
    float plume = cloud(q * float2(3.2, 1.7) + warp * 2.9 + float2(0, t * 0.42));
    float reach = 0.22 + 0.72 * loud;
    float amber = smoothstep(0.32, 0.72, plume + 0.42 * (1 - depth / reach)) * smoothstep(reach * 1.5, reach * 0.2, depth);
    float3 c = mix(float3(0.045, 0.014, 0.006), float3(0.62, 0.27, 0.075), amber);
    c = mix(c, float3(0.9, 0.55, 0.22), amber * amber * smoothstep(0.55, 0.8, plume));
    c += float3(0.36, 0.11, 0.02) * pow(abs(side), 5.0) * 0.8;
    c += float3(0.24, 0.07, 0.012) * smoothstep(-0.72, -0.95, p.y);
    float line = 0.115 + 0.03 * noise(float2(q.x * 3 + t * 0.1, 2)) + 0.045 * loud;
    float froth = smoothstep(line + 0.02, line - 0.035, depth);
    float grain = noise(q * 60), fleck = noise(q * 26 + 5);
    float3 foam = mix(float3(0.7, 0.42, 0.17), float3(0.93, 0.7, 0.42), smoothstep(line, 0.0, depth)) * (0.86 + 0.2 * grain);
    foam = mix(foam, float3(0.5, 0.25, 0.08), 0.35 * smoothstep(0.6, 0.85, fleck));
    c = mix(c, foam, froth);
    return c * (0.62 + 0.5 * max(0.0, dot(n, sun)) + 0.12 * (1 - abs(side)));
}

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float zoom = 2.72 / min(1.0, sound.aspect / 0.95), t = sound.time, top = filled(sound);
    float2 s = float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y) * zoom;
    float pixel = zoom / sound.height, tilt = 0.24;
    float3 ahead = float3(0, -sin(tilt), cos(tilt)), up = float3(0, cos(tilt), sin(tilt));
    float3 eye = float3(0, 0.14, 0) - ahead * 6;
    float3 ray = normalize(ahead * 6 + float3(1, 0, 0) * s.x + up * s.y);
    float4 c = float4(0);

    float3 ground = eye + ray * ((-1.115 - eye.y) / ray.y);
    float far = length((ground.xz - float2(0.16, 0.05)) * float2(1, 0.8));
    c.a = 0.55 * smoothstep(1.05, 0.3, far);
    float gleam = exp(-dot(ground.xz - float2(0.42, 0.1), ground.xz - float2(0.42, 0.1)) * 9) * (0.4 + 0.5 * sound.level);
    c.rgb = float3(0.75, 0.33, 0.08) * gleam * 0.7;
    c.a = max(c.a, gleam * 0.4);

    float2 e = float2(0.0015, 0);
    float solid = 4.6, near = 9, found = 0;
    for (int i = 0; i < 90; i++) {
        float3 p = eye + ray * solid;
        float d = min(metalwork(p), stream(p, top, sound, from));
        near = min(near, d);
        if (d < 0.001) { found = 1; break; }
        solid += d;
        if (solid > 7.6) break;
    }
    float3 hitAt = eye + ray * solid;
    float4 thing = float4(0);
    if (found > 0 || near < pixel) {
        float3 p = hitAt;
        bool isSteel = metalwork(p) < stream(p, top, sound, from);
        float3 n;
        if (isSteel) n = normalize(float3(metalwork(p + e.xyy) - metalwork(p - e.xyy), metalwork(p + e.yxy) - metalwork(p - e.yxy), metalwork(p + e.yyx) - metalwork(p - e.yyx)));
        else n = normalize(float3(stream(p + e.xyy, top, sound, from) - stream(p - e.xyy, top, sound, from), 0.0001, stream(p + e.yyx, top, sound, from) - stream(p - e.yyx, top, sound, from)));
        float3 mirror = reflect(ray, n), ink;
        if (isSteel) {
            ink = studio(mirror) * (0.82 + 0.1 * n.y) * float3(0.97, 0.99, 1.02);
            ink = mix(ink, float3(0.4, 0.17, 0.05), 0.35 * smoothstep(1.0, 0.86, p.y));
        } else {
            float fall = 0.95 - p.y;
            float stripe = cloud(float2(n.x * 1.6 + p.x * 4, fall * 3.4 - t * 5));
            ink = mix(float3(0.3, 0.11, 0.03), float3(0.86, 0.5, 0.17), smoothstep(0.3, 0.7, stripe)) * (0.55 + 0.6 * max(0.0, -n.z));
            ink += studio(mirror) * 0.22 * pow(max(0.0, 1 + dot(ray, n)), 2.0) + pow(max(0.0, dot(mirror, normalize(float3(-0.6, 0.5, -0.6)))), 30.0) * 0.8;
        }
        thing = float4(ink, 1) * (found > 0 ? 1.0 : clamp(1 - near / pixel, 0.0, 1.0));
    }

    float enter = 4.6, edge = 9, meets = 0;
    for (int i = 0; i < 80; i++) {
        float d = glass(eye + ray * enter);
        edge = min(edge, d);
        if (d < 0.001) { meets = 1; break; }
        enter += d;
        if (enter > 7.6) break;
    }
    if (meets > 0 || edge < pixel) {
        float3 p = eye + ray * enter;
        float3 n = normalize(float3(glass(p + e.xyy) - glass(p - e.xyy), glass(p + e.yxy) - glass(p - e.yxy), glass(p + e.yyx) - glass(p - e.yyx)));
        float r = length(p.xz);
        bool isOpen = n.y > 0.7 && r < wide(p.y) - 0.058;
        float3 inward = isOpen ? ray : normalize(ray - n * 0.1);
        float go = 0.002, wet = 0;
        for (int i = 0; i < 60; i++) {
            float d = coffee(p + inward * go, top, sound);
            if (d < 0.0015) { wet = 1; break; }
            go += d;
            if (go > 1.8) break;
        }
        float4 within = float4(c.rgb, c.a);
        within.rgb += float3(0.05, 0.055, 0.06);
        within.a = max(within.a, 0.1);
        if (wet > 0) {
            float3 q = p + inward * go;
            float3 m = normalize(float3(coffee(q + e.xyy, top, sound) - coffee(q - e.xyy, top, sound), coffee(q + e.yxy, top, sound) - coffee(q - e.yxy, top, sound), coffee(q + e.yyx, top, sound) - coffee(q - e.yyx, top, sound)));
            float3 ink = body(q, m, top, sound);
            if (m.y > 0.55) ink += studio(reflect(inward, m)) * 0.09;
            within = float4(ink, 1);
        } else {
            float out = 0.004;
            for (int i = 0; i < 40; i++) {
                float d = -glass(p + inward * out);
                if (d < 0.001 && i > 2) break;
                out += max(d, 0.004);
            }
            float3 q = p + inward * out;
            float3 m = normalize(float3(glass(q + e.xyy) - glass(q - e.xyy), glass(q + e.yxy) - glass(q - e.yxy), glass(q + e.yyx) - glass(q - e.yyx)));
            float back = pow(1 - abs(dot(inward, m)), 2.5);
            float3 seen = studio(reflect(inward, -m)) * (0.08 + 0.5 * back);
            float heavy = smoothstep(-0.93, -0.98, q.y);
            within.rgb = within.rgb * (1 - 0.4 * back) + seen + float3(0.2, 0.1, 0.03) * heavy * 0.35;
            within.a = max(within.a, clamp(max(max(seen.r, seen.g), seen.b) + 0.3 * back, 0.0, 1.0));
        }
        float wetAt = wet > 0 ? enter + go : 9.0;
        if (thing.a > 0 && solid < wetAt + 0.02) within = float4(thing.rgb + within.rgb * (1 - thing.a), max(within.a, thing.a));
        float glance = 0.045 + 0.95 * pow(1 - max(0.0, -dot(ray, n)), 4.0);
        float3 shine = studio(reflect(ray, n)) * glance * (isOpen ? 0.0 : 1.0);
        float rim = smoothstep(0.075, 0.03, abs(p.y - 0.4)) * smoothstep(wide(p.y) - 0.07, wide(p.y) - 0.04, r);
        shine += float3(0.75, 0.78, 0.8) * rim * (0.35 + 0.5 * max(0.0, dot(n, normalize(float3(-0.5, 0.6, -0.4)))));
        float cover = meets > 0 ? 1.0 : clamp(1 - edge / pixel, 0.0, 1.0);
        float4 cup = float4(within.rgb * (1 - 0.5 * glance) + shine, min(1.0, max(within.a, max(shine.r, max(shine.g, shine.b)))));
        c = mix(c, cup, cover);
        if (solid < enter) c = float4(thing.rgb + c.rgb * (1 - thing.a), max(c.a, thing.a));
    } else {
        c = float4(thing.rgb + c.rgb * (1 - thing.a), max(c.a, thing.a));
    }

    float2 air = float2(s.x * 1.5 + 0.6 * noise(float2(s.y * 1.6 - t * 0.6, 1)), s.y * 0.9 - t * 0.35);
    float steam = smoothstep(0.5, 0.95, cloud(air * 1.6 + 1.2 * noise(air * 1.8))) * smoothstep(0.75, 0.1, abs(s.x)) * smoothstep(top - 0.1, top + 0.5, s.y) * smoothstep(1.5, 0.7, s.y);
    c.rgb = c.rgb * (1 - 0.3 * steam) + 0.3 * steam;
    return float4(c.rgb, 1 + max(c.a, 0.3 * steam));
}
