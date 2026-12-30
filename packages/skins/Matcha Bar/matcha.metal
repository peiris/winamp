float noise(float2 p) {
    float2 id = floor(p), at = fract(p);
    at = at * at * (3 - 2 * at);
    float n = id.x + id.y * 57;
    return mix(mix(random(n), random(n + 1), at.x), mix(random(n + 57), random(n + 58), at.x), at.y);
}
float2 turned(float2 p, float angle) {
    float c = cos(angle), s = sin(angle);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}
float2 whiskAt(constant Sound &sound) {
    float t = sound.time * 1.1;
    return float2(0.36 * cos(t) + 0.13 * sin(t * 7.3), 0.12 + 0.24 * sin(t * 0.83) + 0.05 * cos(t * 7.3));
}

// The canvas is the tea seen from above: its height, how fast that changes, the foam, and the loudness.
float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = uv * 2 - 1;
    float r = length(p), e = 0.011;
    float4 here = from.last.sample(smooth, uv);
    float near = from.last.sample(smooth, uv + float2(e, 0)).x + from.last.sample(smooth, uv - float2(e, 0)).x + from.last.sample(smooth, uv + float2(0, e)).x + from.last.sample(smooth, uv - float2(0, e)).x;
    float wide = from.last.sample(smooth, uv + e * 0.7).x + from.last.sample(smooth, uv - e * 0.7).x + from.last.sample(smooth, uv + float2(e, -e) * 0.7).x + from.last.sample(smooth, uv + float2(-e, e) * 0.7).x;
    float speed = here.y + 1.3 * ((near + wide) / 8 - here.x);
    float side = abs(atan2(p.x, p.y)) / 3.1415927;
    float loud = band(sound, side);
    float ring = exp(-(r - 0.3) * (r - 0.3) * 300);
    speed += 0.011 * ring * loud * sin(sound.time * 17) - 0.012 * here.x;
    float2 w = whiskAt(sound);
    float d = length(p - w);
    speed -= 0.0035 * exp(-d * d * 90) * (0.4 + sound.level);
    speed += 0.012 * (sound.beat > 0.8 ? 1.0 : 0.0) * (exp(-r * r * 60) - 0.4 * exp(-r * r * 24));
    speed *= 0.984;
    float height = (here.x + speed) * 0.994 * smoothstep(1.0, 0.9, r);
    float turn = sound.step * 0.35;
    float2 back = turned(p, turn);
    float2 pull = float2(-(p.y - w.y), p.x - w.x) * exp(-d * d * 14) * sound.step * 2.4;
    float foam = from.last.sample(smooth, (back + pull) * 0.5 + 0.5).z;
    foam *= 1 - 0.09 * sound.step;
    foam += sound.step * (1.6 + 3 * sound.level) * exp(-d * d * 42);
    foam = min(foam, 1.15);
    return float4(height, speed, foam, 1);
}

float3 room(float3 d) {
    float3 c = mix(float3(0.2, 0.17, 0.12), float3(0.62, 0.6, 0.52), smoothstep(-0.1, 1.0, d.y));
    float2 pane = float2(d.x + 0.42, d.z - 0.5) / max(d.y, 0.05);
    float2 frame = abs(pane) - float2(0.62, 0.5);
    float window = smoothstep(0.05, -0.02, max(frame.x, frame.y)) * step(0.05, d.y);
    float2 bars = abs(fract(pane * float2(2.42, 3.0) + 0.5) - 0.5);
    window *= smoothstep(0.03, 0.075, min(bars.x, bars.y));
    return c + float3(1.9, 1.85, 1.6) * window;
}
float bowl(float3 p) {
    float r = length(p.xz);
    float2 q = float2(r, p.y - 0.12), size = float2(1.2, 1.12);
    float k = length(q / size), g = length(q / (size * size));
    float skin = abs(k * (k - 1) / g + 0.045) - 0.045;
    float wavy = 0.012 * sin(3 * atan2(p.z, p.x) + 1);
    float cut = p.y - wavy;
    float body = max(skin, cut);
    float2 lip = float2(r - 1.146, p.y - wavy);
    float rim = length(lip) - 0.052;
    float h = clamp(0.5 + 0.5 * (rim - body) / 0.05, 0.0, 1.0);
    body = mix(rim, body, h) - 0.05 * h * (1 - h);
    float2 foot = abs(float2(r - 0.5, p.y + 1.02)) - float2(0.06, 0.09);
    return min(body, length(max(foot, 0.0)) + min(max(foot.x, foot.y), 0.0) - 0.02);
}
float3 facing(float3 p) {
    float2 e = float2(0.002, 0);
    return normalize(float3(bowl(p + e.xyy) - bowl(p - e.xyy), bowl(p + e.yxy) - bowl(p - e.yxy), bowl(p + e.yyx) - bowl(p - e.yyx)));
}
float3 bubbles(float2 p, float seed) {
    float2 id = floor(p), at = fract(p);
    float3 best = float3(9, 0, 0);
    for (int y = -1; y < 2; y++) for (int x = -1; x < 2; x++) {
        float2 cell = float2(float(x), float(y));
        float n = id.x + cell.x + (id.y + cell.y) * 71 + seed;
        float2 way = cell + 0.15 + 0.7 * float2(random(n), random(n + 0.37)) - at;
        float size = 0.28 + 0.3 * random(n + 0.71), far = length(way) / size;
        if (far < best.x) best = float3(far, random(n + 0.11), way.y / size);
    }
    return best;
}

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float zoom = 1.2 / min(1.0, sound.aspect / 1.36);
    float2 s = float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y);
    float tilt = 0.77;
    float3 ahead = float3(0, -sin(tilt), cos(tilt)), up = float3(0, cos(tilt), sin(tilt));
    float3 eye = float3(0, -0.2, 0) - ahead * 7;
    float2 at = s * zoom * 2.02 + float2(0, -0.02);
    float3 ray = normalize(ahead * 7 + float3(1, 0, 0) * at.x + up * at.y);
    float3 sun = normalize(float3(-0.5, 0.85, 0.35));
    float t = 5.2, near = 9, hit = 0;
    for (int i = 0; i < 72; i++) {
        float d = bowl(eye + ray * t);
        near = min(near, d);
        if (d < 0.0012) { hit = 1; break; }
        t += d * 0.85;
        if (t > 9.5) break;
    }
    float pixel = zoom * 2.02 / sound.height;
    float tea = (-0.17 - eye.y) / ray.y;
    float3 q = eye + ray * tea;
    float2 disc = q.xz / 1.12;
    float4 c = float4(0);
    float2 w = whiskAt(sound);

    float3 floorAt = eye + ray * ((-1.12 - eye.y) / ray.y);
    float shade = length((floorAt.xz - float2(0.22, -0.12)) * float2(1, 1.05));
    c.a = 0.5 * smoothstep(1.55, 0.6, shade);

    if (tea < t && length(disc) < 1) {
        float lift = from.last.sample(smooth, disc * 0.5 + 0.5).x;
        disc -= ray.xz / ray.y * lift * 0.3;
        float2 spot = disc * 0.5 + 0.5;
        float4 state = from.last.sample(smooth, spot);
        float e = 0.006;
        float2 slope = float2(from.last.sample(smooth, spot + float2(e, 0)).x - from.last.sample(smooth, spot - float2(e, 0)).x,
                              from.last.sample(smooth, spot + float2(0, e)).x - from.last.sample(smooth, spot - float2(0, e)).x) / (e * 4);
        float r = length(disc);
        float meniscus = smoothstep(0.93, 1.0, r);
        slope *= 1.5;
        float3 n = normalize(float3(-slope.x + disc.x * meniscus * -0.8, 1, -slope.y + disc.y * meniscus * -0.8));
        float2 drift = turned(disc, 0.35 * sound.time);
        float swirl = noise(drift * 3.2 + 1.4 * noise(drift * 2.1));
        float3 deep = mix(float3(0.24, 0.36, 0.035), float3(0.42, 0.56, 0.09), swirl * 0.75 + 0.25);
        float bright = clamp(0.45 - slope.x * 0.9 + slope.y * 0.9 + 2.5 * state.x, 0.0, 1.0);
        float3 ink = deep * (0.62 + 0.8 * bright) + float3(0.17, 0.2, 0.03) * bright * bright;
        float foam = clamp(state.z * (0.72 + 0.6 * noise(drift * 9)), 0.0, 1.0);
        float3 froth = mix(float3(0.6, 0.72, 0.24), float3(0.87, 0.93, 0.58), smoothstep(0.2, 0.9, foam));
        froth *= 0.8 + 0.35 * bright;
        ink = mix(ink, froth, 0.88 * smoothstep(0.12, 0.62, foam));
        float cover = smoothstep(0.12, 0.5, foam + 0.12 * smoothstep(0.86, 0.97, r));
        for (int i = 0; i < 2; i++) {
            float size = i == 0 ? 26.0 : 54.0;
            float3 b = bubbles(drift * size, float(i) * 400);
            float here = step(b.y, cover * (i == 0 ? 0.55 : 0.85)) * smoothstep(1.0, 0.9, b.x);
            float edge = smoothstep(0.55, 0.95, b.x);
            float3 skin = mix(float3(0.74, 0.84, 0.4), float3(0.95, 0.98, 0.74), edge);
            ink = mix(ink, skin * (0.84 + 0.3 * b.z), here * (0.28 + 0.5 * edge));
            ink += here * 0.55 * smoothstep(0.3, 0.1, length(float2(b.x * 0.6, b.z - 0.45)));
        }
        ink *= mix(1.0, 0.45, smoothstep(0.8, 1.0, r)) * (0.86 + 0.2 * clamp(dot(disc, float2(0.5, -0.5)) + 0.5, 0.0, 1.0));
        float2 cast = disc - w - float2(0.1, -0.06);
        float dark = exp(-dot(cast * float2(1, 1.5), cast * float2(1, 1.5)) * 28);
        float2 along = float2(dot(cast, float2(0.93, -0.37)), dot(cast, float2(0.37, 0.93)));
        dark = max(dark, 0.6 * smoothstep(0.07, 0.02, abs(along.y)) * smoothstep(0.0, 0.1, along.x) * smoothstep(0.8, 0.5, along.x));
        ink *= 1 - 0.45 * dark;
        float3 mirror = reflect(ray, n);
        float glance = 0.045 + 0.95 * pow(1 - max(0.0, -dot(ray, n)), 5.0);
        float3 seen = room(mirror);
        float gloss = 1 - 0.65 * cover;
        ink += seen * glance * 1.6 * gloss;
        ink += float3(1, 1, 0.85) * pow(max(0.0, dot(mirror, sun)), 160.0) * 1.1 * gloss;
        c = float4(ink, 1);
    } else {
        float3 p = eye + ray * t;
        if (hit > 0 || near < pixel) {
            float3 n = facing(p);
            float r = length(p.xz), around = atan2(p.z, p.x);
            bool isInside = dot(n.xz, p.xz) < 0;
            float light = 0.66 + 0.5 * max(0.0, dot(n, sun)) + 0.18 * n.y;
            float drip = -0.17 - 0.13 * sin(around * 5 + 0.8) * sin(around * 2.0 + 1.3) - 0.07 * sin(around * 11);
            float glaze = isInside ? 1.0 : smoothstep(-0.012, 0.012, p.y - drip);
            float grain = noise(float2(around * 60, p.y * 70)), blotch = noise(float2(around * 7, p.y * 6));
            float3 clay = mix(float3(0.84, 0.8, 0.68), float3(0.93, 0.9, 0.8), blotch) * (0.9 + 0.14 * grain);
            clay = mix(clay, float3(0.5, 0.42, 0.28), 0.5 * smoothstep(0.86, 0.95, grain));
            float3 teal = mix(float3(0.12, 0.35, 0.31), float3(0.36, 0.63, 0.55), clamp(0.5 + 0.9 * p.y + 0.35 * blotch, 0.0, 1.0));
            teal = mix(teal, float3(0.72, 0.9, 0.82), smoothstep(-0.03, 0.035, p.y));
            if (isInside) teal *= 0.5 + 0.55 * smoothstep(-0.2, 0.02, p.y);
            float ridge = isInside ? 0.0 : smoothstep(0.045, 0.0, abs(p.y - drip - 0.012));
            float3 ink = mix(clay, teal, glaze) * light;
            ink += float3(0.5, 0.72, 0.64) * ridge * glaze * 0.35;
            float3 mirror = reflect(ray, n);
            float glance = 0.05 + 0.8 * pow(1 - max(0.0, -dot(ray, n)), 4.0);
            ink += room(mirror) * glance * mix(0.12, 0.75, glaze);
            ink *= 1 - 0.55 * smoothstep(-0.55, -1.1, p.y);
            float cover = hit > 0 ? 1.0 : clamp(1 - near / pixel, 0.0, 1.0);
            c = float4(ink * cover, max(c.a, cover));
        }
    }

    float3 base = float3(w.x * 1.12, -0.17, w.y * 1.12) - eye;
    float2 foot = float2(base.x, dot(base, up)) * 7 / dot(base, ahead);
    float stir = sound.time * 1.1 * 7.3;
    float2 h = turned(at - foot, 0.2 + 0.05 * sin(stir) + 0.1 * w.x) / 1.42;
    float2 pic = float2(h.x * 512.0 / 208 + 0.5, 0.965 - h.y);
    if (pic.x > 0 && pic.x < 1 && pic.y > 0 && pic.y < 1) {
        float flick = 0.02 * sin(stir * 2) * smoothstep(0.55, 1.0, pic.y);
        float4 whisk = from.images[0].sample(smooth, float2(clamp(pic.x + flick, 0.0, 1.0), pic.y));
        float sunk = smoothstep(0.985, 0.9, pic.y + 0.05 * (pic.x - 0.5) * (pic.x - 0.5) * 4);
        whisk *= sunk;
        whisk.rgb *= mix(0.8, 1.04, smoothstep(1.0, 0.7, pic.y));
        c = float4(whisk.rgb + c.rgb * (1 - whisk.a), max(c.a, whisk.a));
    }

    float2 air = float2(s.x * 2.4 + 0.5 * noise(float2(s.y * 3 - sound.time * 0.5, 3)), s.y * 1.5 - sound.time * 0.22);
    float steam = smoothstep(0.52, 0.95, noise(air * 2 + 1.5 * noise(air * 2.3))) * smoothstep(0.62, 0.05, length(s * float2(0.9, 1) - float2(0, 0.1)));
    c.rgb = c.rgb * (1 - 0.16 * steam) + 0.16 * steam;
    return float4(c.rgb, 1 + max(c.a, 0.16 * steam));
}
