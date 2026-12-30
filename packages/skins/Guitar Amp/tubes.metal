float noise(float2 p) {
    float2 id = floor(p), at = fract(p);
    at = at * at * (3 - 2 * at);
    float n = id.x + id.y * 57;
    return mix(mix(random(n), random(n + 1), at.x), mix(random(n + 57), random(n + 58), at.x), at.y);
}
float box(float2 p, float2 size, float round) {
    float2 q = abs(p) - size + round;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round;
}
float4 over(float4 under, float3 ink, float cover) {
    cover = clamp(cover, 0.0, 1.0);
    return float4(mix(under.rgb, ink, cover), max(under.a, cover));
}
float3 studio(float3 d) {
    float3 c = mix(float3(0.07, 0.05, 0.04), float3(0.5, 0.46, 0.4), smoothstep(-0.6, 0.9, d.y));
    c += float3(1.5, 1.42, 1.28) * smoothstep(0.05, 0.0, abs(d.x + 0.6) - 0.11) * smoothstep(-0.8, -0.2, d.y);
    c += float3(0.7, 0.66, 0.6) * smoothstep(0.05, 0.0, abs(d.x - 0.78) - 0.035) * smoothstep(-0.7, 0.0, d.y);
    return c;
}
// Half the width of the glass at a height from 0 at its foot to 1 at its tip.
float bulb(float y) {
    if (y > 0.93) return 0.05 * sqrt(max(0.0, 1 - (y - 0.93) * (y - 0.93) / 0.0049)) + 0.0;
    float dome = 0.3 * sqrt(max(0.0, 1 - pow(max(0.0, (y - 0.64) / 0.3), 2.3)));
    float foot = mix(0.225, 0.3, smoothstep(0.02, 0.17, y));
    return max(min(dome, foot), y > 0.9 ? 0.05 : 0.0);
}

// The canvas keeps how warm each tube is, because a real one takes a moment to cool.
float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    float tube = floor(uv.x * 5);
    float loud = 0;
    for (int i = 0; i < 4; i++) loud = max(loud, band(sound, (tube + (float(i) + 0.5) / 4) / 5 * 0.9));
    float2 old = from.last.sample(smooth, float2((tube + 0.5) / 5, 0.5)).xy;
    float up = max(loud, old.x - (old.x - loud) * min(1.0, sound.step * 3.2));
    float fast = max(loud, old.y - (old.y - loud) * min(1.0, sound.step * 9));
    return float4(mix(old.x, up, min(1.0, sound.step * 16)), fast, 0, 1);
}

float4 tubeAt(float2 p, float tall, float2 heat, float n, float pixel, constant Sound &sound) {
    float4 c = float4(0);
    float x = p.x / tall, y = p.y / tall, t = sound.time, px = pixel / tall;
    float warm = 0.16 + 1.05 * heat.x, flicker = 0.94 + 0.06 * sin(t * 31 + n * 9) * heat.y;
    float3 ember = float3(1, 0.36, 0.055), hot = float3(1, 0.74, 0.34);
    float w = bulb(clamp(y, 0.0, 1.0)), u = x / max(w, 0.001);
    float inside = y > 0.0 && y < 1.0 ? clamp((w - abs(x)) / px, 0.0, 1.0) : 0.0;

    if (inside > 0) {
        float round = sqrt(max(0.0, 1 - u * u));
        float3 air = float3(0.035, 0.02, 0.012) + ember * warm * 0.34 * exp(-abs(y - 0.4) * 2.8) * (0.35 + 0.65 * round);
        c = over(c, air, inside * 0.78);

        float rod = min(abs(abs(x) - 0.15), abs(abs(x) - 0.06)) - 0.005;
        c = over(c, float3(0.5, 0.42, 0.34) * (0.45 + 0.5 * warm), inside * clamp(-rod / px + 0.5, 0.0, 1.0) * step(y, 0.8));

        float plate = box(float2(x, y - 0.43), float2(0.185, 0.235), 0.02);
        float across = clamp(x / 0.185, -1.0, 1.0), bend = sqrt(max(0.0, 1 - across * across * 0.92));
        float3 pn = normalize(float3(across, 0, -bend));
        float rib = 0.5 + 0.5 * cos(x * 150);
        float3 gray = float3(0.17, 0.165, 0.17) * (0.5 + 0.7 * bend) + studio(reflect(float3(0, -0.1, 1), pn)) * 0.13;
        gray *= 0.8 + 0.25 * smoothstep(0.3, 0.8, rib) * step(0.05, abs(across));
        gray *= 0.88 + 0.2 * noise(float2(x * 90, y * 14));
        float seam = smoothstep(0.004, 0.0, abs(abs(y - 0.43) - 0.19));
        gray *= 1 - 0.5 * seam;
        gray += ember * warm * (0.2 * smoothstep(0.16, 0.24, abs(y - 0.43)) + 0.1 * bend);
        c = over(c, gray, inside * clamp(-plate / px + 0.5, 0.0, 1.0));

        float window = box(float2(abs(x) - 0.0, y - 0.43), float2(0.062, 0.17), 0.03);
        float coil = 0.5 + 0.5 * cos(y * 190);
        float core = exp(-x * x * 900), glowIn = exp(-abs(x) * 17);
        float3 fire = ember * (0.18 + 1.5 * warm * glowIn) + hot * core * warm * 1.5 * flicker;
        fire *= 0.62 + 0.45 * coil;
        fire += float3(1, 0.95, 0.8) * core * smoothstep(0.55, 1.1, warm) * 0.8;
        float open = clamp(-window / px + 0.5, 0.0, 1.0);
        c = over(c, fire, inside * open);
        c.rgb += inside * (1 - open) * ember * warm * 0.7 * exp(-max(window, 0.0) * 34);

        for (int i = 0; i < 2; i++) {
            float at = i == 0 ? 0.69 : 0.175;
            float2 q = float2(x / 0.215, (y - at) / 0.03);
            float disc = (1 - length(q)) * 0.03;
            float3 mica = float3(0.72, 0.66, 0.56) * (0.35 + 0.35 * q.y) + ember * warm * (0.75 - 0.3 * q.y) * exp(-q.x * q.x * 1.4);
            c = over(c, mica, inside * clamp(disc / px + 0.5, 0.0, 1.0) * 0.9);
        }
        float tips = exp(-pow((abs(y - 0.43) - 0.262) * 70, 2.0)) * exp(-x * x * 260);
        c.rgb += inside * (hot * 1.5 + ember) * tips * warm * flicker;

        float getter = smoothstep(0.735, 0.8, y + 0.02 * noise(float2(x * 14, n)));
        float slant = clamp((y - 0.64) / 0.3, 0.0, 1.0);
        float3 gn = normalize(float3(u * 0.95, slant * 1.1 + 0.05, -round - 0.1));
        float3 silver = studio(reflect(float3(0, -0.12, 1), gn)) * float3(0.95, 0.93, 0.92) + ember * warm * 0.35 * smoothstep(0.9, 0.74, y);
        c = over(c, silver, inside * getter * 0.94);

        float blue = heat.y * heat.y * (0.5 + 0.5 * noise(float2(x * 7 + n, y * 5 - t * 1.4)));
        c.rgb += inside * float3(0.16, 0.26, 1.0) * blue * smoothstep(0.45, 1.0, abs(u)) * smoothstep(0.72, 0.5, y) * smoothstep(0.1, 0.25, y) * 0.95;

        float3 g = normalize(float3(u, slant * slant * 1.3 - 0.3 * smoothstep(0.17, 0.02, y), -round - 0.02));
        float edge = pow(1 - round, 2.4);
        float3 shine = studio(reflect(float3(0, -0.12, 1), g)) * (0.06 + 0.6 * edge);
        shine += float3(1, 0.97, 0.9) * 0.62 * smoothstep(0.035, 0.0, abs(u + 0.62) - 0.055) * smoothstep(0.14, 0.24, y) * smoothstep(0.78, 0.6, y);
        shine += float3(1, 0.95, 0.88) * 0.24 * smoothstep(0.03, 0.0, abs(u - 0.74) - 0.018) * smoothstep(0.16, 0.26, y) * smoothstep(0.74, 0.55, y);
        c.rgb += inside * shine;
        c.a = max(c.a, inside * max(shine.r, 0.3 * edge));
    }
    float skirt = box(float2(x, y + 0.045), float2(0.255, 0.075), 0.025);
    float b = clamp(x / 0.255, -1.0, 1.0);
    float3 bn = normalize(float3(b, 0.05, -sqrt(max(0.0, 1 - b * b)) - 0.02));
    float3 black = float3(0.05, 0.032, 0.026) + studio(reflect(float3(0, -0.1, 1), bn)) * 0.24 + ember * warm * 0.25 * smoothstep(-0.05, 0.03, y);
    black *= 1 - 0.5 * smoothstep(0.004, 0.0, abs(y + 0.03));
    c = over(c, black, clamp(-skirt / px + 0.5, 0.0, 1.0));
    return c;
}

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float zoom = 1 / min(1.0, sound.aspect / 1.28);
    float2 s = float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y) * zoom;
    float pixel = zoom / sound.height, wide = min(sound.aspect * zoom, 1.7), pitch = wide / 5.1;
    float shelf = -0.27;
    float4 c = float4(0);

    float deck = box(s - float2(0, shelf - 0.075), float2(wide * 0.5 - 0.012, 0.085), 0.02);
    float under = box(s - float2(0, shelf - 0.115), float2(wide * 0.5 - 0.03, 0.08), 0.03);
    c.a = 0.55 * smoothstep(0.06, -0.02, under);
    float3 halo = float3(0);
    for (int i = 0; i < 5; i++) {
        float x = (float(i) - 2) * pitch;
        float2 heat = from.last.sample(smooth, float2((float(i) + 0.5) / 5, 0.5)).xy;
        float2 q = (s - float2(x, shelf + 0.3)) * float2(1.25, 0.8);
        halo += float3(1, 0.38, 0.08) * (0.06 + 0.42 * heat.x) * exp(-dot(q, q) * 26);
    }
    c.rgb += halo;
    c.a = max(c.a, min(1.0, halo.r));

    float top = shelf + 0.01 - s.y;
    if (deck < pixel) {
        float flat = smoothstep(0.1, 0.095, top);
        float brush = 0.85 + 0.2 * noise(float2(s.x * 9, s.y * 900)) + 0.06 * noise(float2(s.x * 60, s.y * 1300));
        float3 steel = mix(float3(0.34, 0.31, 0.29), float3(0.62, 0.58, 0.54), flat) * brush;
        steel = mix(steel, steel * (0.72 + 0.6 * exp(-pow((s.x + 0.32) * 4, 2.0))), 0.8);
        for (int i = 0; i < 5; i++) {
            float x = (float(i) - 2) * pitch;
            float2 heat = from.last.sample(smooth, float2((float(i) + 0.5) / 5, 0.5)).xy;
            float2 q = s - float2(x, shelf - 0.03);
            steel *= 1 - 0.75 * flat * exp(-pow(length(q * float2(1, 3.4)) / 0.1, 4.0));
            float streak = exp(-pow(q.x / (0.035 + 0.35 * max(top, 0.0)), 2.0));
            steel += float3(1, 0.4, 0.09) * (0.1 + 0.75 * heat.x) * streak * (flat * 0.75 * smoothstep(0.03, 0.09, top) + 0.22 * (1 - flat));
        }
        steel += 0.5 * smoothstep(0.004, 0.0, abs(top - 0.0975)) + 0.25 * smoothstep(0.004, 0.0, abs(deck + 0.004));
        steel *= mix(1.0, 0.75, smoothstep(0.1, 0.17, top));
        c = over(c, steel, clamp(-deck / pixel + 0.5, 0.0, 1.0));
        for (int i = 0; i < 6; i++) {
            float2 q = s - float2((float(i) - 2.5) * pitch, shelf - 0.123);
            float r = length(q) / 0.014;
            float3 screw = float3(0.75, 0.71, 0.66) * (0.7 + 0.5 * dot(q / 0.014, float2(-0.5, 0.7)));
            screw *= 1 - 0.75 * smoothstep(0.24, 0.14, abs(q.x * cos(float(i)) + q.y * sin(float(i))) / 0.014);
            c = over(c, float3(0.12, 0.1, 0.09), clamp((1.25 - r) * 0.014 / pixel, 0.0, 1.0) * 0.7);
            c = over(c, screw, clamp((1 - r) * 0.014 / pixel, 0.0, 1.0));
        }
    }
    for (int i = 0; i < 5; i++) {
        float n = float(i), size = i == 1 || i == 3 ? 0.6 : i == 2 ? 0.66 : 0.54;
        size *= min(1.0, pitch / 0.335) * (1 + 0.0 * n);
        float2 p = s - float2((n - 2) * pitch, shelf + 0.045);
        if (abs(p.x) > size * 0.32) continue;
        float2 heat = from.last.sample(smooth, float2((n + 0.5) / 5, 0.5)).xy;
        float4 one = tubeAt(p, size, heat, n, pixel, sound);
        c = float4(c.rgb * (1 - one.a) + one.rgb, max(c.a, one.a));
    }
    return float4(c.rgb, 1 + clamp(c.a, 0.0, 1.0));
}
