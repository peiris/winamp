float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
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
    float across = floor(sound.aspect * 0.9 / 0.05), down = 17;
    across -= fmod(across + 1, 2.0);
    const float size = 0.05;
    float2 at = float2(p.x / size + across * 0.5, p.y / size + down * 0.5), id = floor(at), q = (fract(at) - 0.5) * size;
    float3 lcd = float3(0.76, 0.9, 0.36);
    float wall = box(p, float2(across, down) * size * 0.5 + 0.012, 0.004);
    c = over(c, lcd, edge(abs(wall) - 0.005, sound));
    if (id.x < 0 || id.y < 0 || id.x >= across || id.y >= down) return done(c);
    float loud = band(sound, (id.x + 0.5) / across), on = 0, skin = 0;
    on = 0.3 * step(id.y + 0.5, loud * down * 0.95);
    float lap = 2 * (across + 1), total = lap * floor((down + 1) / 4), pair = floor(id.y / 4), row = id.y - pair * 4;
    float order = -1;
    if (row == 0) order = pair * lap + id.x;
    if (row == 1 && id.x == across - 1) order = pair * lap + across;
    if (row == 2) order = pair * lap + across + across - id.x;
    if (row == 3 && id.x == 0) order = pair * lap + 2 * across + 1;
    total += across;
    float head = floor(fmod(sound.time * (9 + 5 * sound.level), total + 30)), body = 9 + floor(46 * sound.level);
    head = floor(fmod(sound.time * 11, total + 30));
    float back = head - order;
    if (order >= 0 && back >= 0 && back < body) { on = 1; skin = 1; }
    float d = box(q, float2(size * 0.43), 0.006);
    if (skin > 0) d = box(q, float2(size * (back == 0 ? 0.5 : 0.45)), 0.008);
    c = over(c, lcd * (0.8 + 0.2 * on), edge(d, sound) * on);
    if (skin > 0 && fmod(order, 3.0) == 0 && back > 0) c = over(c, float3(0.1, 0.18, 0.06), edge(box(q, float2(size * 0.16), 0.0), sound));
    if (skin > 0 && back == 0) c = over(c, float3(0.1, 0.18, 0.06), edge(length(float2(abs(q.x) - 0.01, q.y - 0.006)) - 0.0055, sound));
    for (int i = 0; i < 5; i++) {
        float n = float(i), meal = floor(sound.time * 0.4 + n * 0.2);
        float2 food = float2(floor(random(meal * 5 + n) * across), floor(random(meal * 3 + n * 9) * 4.99) * 4 + 0.0);
        if (id.x == food.x && id.y == min(food.y, down - 1) && skin < 1) {
            float berry = abs(q.x) + abs(q.y) - size * (0.36 + 0.18 * sound.beat);
            c = over(c, float3(0.93, 1, 0.65), edge(berry, sound));
        }
    }
    return done(c);
}
