float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float box(float2 p, float2 size, float round) {
    float2 q = abs(p) - size + round;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round;
}
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 over(float4 under, float3 ink, float cover) { return mix(under, float4(ink, 1), clamp(cover, 0.0, 1.0)); }
float4 shine(float4 under, float3 light) { return float4(under.rgb + max(light, 0.0), under.a); }
// An alpha above 1 keeps dark parts solid.
float4 done(float4 c) { return float4(c.rgb, 1 + c.a); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

constant int alien[8] = { 260, 136, 508, 886, 2047, 1533, 1285, 216 };
constant int squid[8] = { 48, 120, 252, 438, 510, 180, 330, 645 };
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float t = sound.time, beat = floor(t * 2);
    for (int i = 0; i < 26; i++) {
        float n = float(i), fall = fract(random(n) - t * (0.05 + 0.1 * random(n + 5)));
        float2 at = float2((random(n + 11) - 0.5) * sound.aspect, fall - 0.5);
        c = over(c, float3(1, 0.93, 0.8), edge(box(p - at, float2(0.004), 0.0), sound) * (0.4 + 0.6 * random(n + 2)));
    }
    const float2 size = float2(0.2, 0.165);
    float march = 0.02 * (abs(fmod(beat, 8.0) - 4) - 2), across = floor((sound.aspect - 0.12) / size.x);
    float column = floor((p.x - march) / size.x + across * 0.5);
    if (column >= 0 && column < across) {
        float loud = band(sound, (column + 0.5) / across), x = p.x - march - (column + 0.5 - across * 0.5) * size.x;
        for (int row = 0; row < 3; row++) {
            float y = 0.36 - float(row) * size.y + 0.09 * (loud - 0.3) * (1.4 - 0.3 * float(row));
            const float pixel = 0.0135;
            float2 q = float2(x, p.y - y) / pixel;
            int wide = row == 0 ? 10 : 11, px = int(floor(q.x + float(wide) * 0.5)), py = int(floor(4 - q.y));
            if (fmod(beat + column, 2.0) > 0.5) px = wide - 1 - px;
            if (px < 0 || px >= wide || py < 0 || py > 7) continue;
            int bits = row == 0 ? squid[py] : alien[py];
            if (py == 7 && fmod(beat, 2.0) > 0.5 && row > 0) bits = 1025;
            float3 ink = row == 0 ? float3(1, 0.31, 0.48) : row == 1 ? float3(1, 0.48, 0.18) : float3(1, 0.79, 0.24);
            if (((bits >> (wide - 1 - px)) & 1) == 1) c = over(c, mix(ink, float3(1), 0.5 * smoothstep(0.4, 0.9, loud)), 1);
        }
    }
    float ship = 0.42 * sin(t * 0.7) * sound.aspect;
    float2 q = p - float2(ship, -0.4);
    float hull = min(box(q, float2(0.075, 0.018), 0.0), min(box(q - float2(0, 0.022), float2(0.062, 0.018), 0.0), box(q - float2(0, 0.05), float2(0.011, 0.028), 0.0)));
    c = over(c, float3(0.97, 0.94, 0.86), edge(hull, sound));
    for (int i = 0; i < 4; i++) {
        float shot = t * 1.7 + float(i) * 0.25, id = floor(shot), when = (id - float(i) * 0.25) / 1.7;
        float x = 0.42 * sin(when * 0.7) * sound.aspect, y = -0.33 + fract(shot) * 0.95;
        float loud = max(past(sound, from, 0.06, max(0.0, t - when)).x, 0.25);
        float d = box(p - float2(x, y), float2(0.005, 0.03 + 0.03 * loud), 0.0);
        c = over(c, float3(0.6, 1, 0.85), edge(d, sound));
        c = shine(c, float3(0.3, 1, 0.75) * 0.35 * exp(-max(d, 0.0) * 45));
    }
    for (int i = 0; i < 20; i++) {
        float x = (float(i) + 0.5) / 20 * sound.aspect - sound.aspect * 0.5, high = 0.01 + 0.07 * sound.levels[i];
        c = over(c, float3(1, 0.31, 0.48), edge(box(p - float2(x, -0.5 + high * 0.5), float2(sound.aspect / 48, high * 0.5), 0.0), sound) * 0.9);
    }
    return done(c);
}
