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

constant int stand[15] = { 768, 1472, 832, 256, 4064, 4112, 8200, 9288, 9288, 24588, 41866, 8456, 4112, 4064, 6192 };
constant int jump[15] = { 192, 928, 704, 256, 4064, 36882, 24588, 11368, 9288, 8200, 9096, 8840, 5008, 4064, 12312 };
constant int note[5] = { 3, 2, 2, 14, 14 };
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float4 c = float4(0);
    float t = sound.time;
    float count = max(1.0, floor((sound.aspect - 0.08) / 0.42)), wide = (sound.aspect - 0.08) / count;
    float at = (p.x + sound.aspect * 0.5 - 0.04) / wide, id = floor(at);
    if (id < 0 || id >= count) return done(c);
    float2 q = float2((fract(at) - 0.5) * wide, p.y + 0.02);
    float room = box(q, float2(wide * 0.5 - 0.02, 0.44), 0.05);
    c = over(c, float3(1, 0.8, 0.15), edge(room, sound));
    c = over(c, float3(0.72, 0.8, 0.6), edge(room + 0.018, sound));
    c = over(c, float3(0.8, 0.87, 0.69), edge(room + 0.026, sound));
    float loud = 0;
    for (int i = 0; i < 4; i++) loud = max(loud, band(sound, (id + (float(i) + 0.5) / 4) / count));
    const float pixel = 0.0185;
    float3 ink = float3(0.11, 0.15, 0.09);
    float inside = edge(room + 0.03, sound), beat = floor(t * 2.4 + id * 0.5), hop = floor((0.2 * loud * abs(sin((t * 2.4 + id * 0.5) * 3.1415927))) / pixel);
    float2 k = floor(float2(q.x / pixel + 8, (q.y + 0.36) / pixel - hop)), gap = abs(fract(float2(q.x, q.y + 0.36) / pixel) - 0.5);
    float square = step(max(gap.x, gap.y), 0.46);
    float2 bars = floor(float2(q.x, q.y + 0.4) / pixel);
    float high = band(sound, clamp((bars.x * pixel / wide + 0.5), 0.0, 1.0)) * 34;
    c = over(c, ink, 0.13 * square * inside * step(bars.y, high));
    if (k.x >= 0 && k.x < 16 && k.y >= 0 && k.y < 15) {
        bool up = fmod(beat, 2.0) > 0.5, flip = fmod(floor(beat / 2), 2.0) > 0.5;
        int row = 14 - int(k.y), column = flip ? int(k.x) : 15 - int(k.x), bits = up ? jump[row] : stand[row];
        if (row > 4 && row < 13) {
            int left = 0, right = 0;
            for (int i = 0; i < 16; i++) if (((bits >> i) & 1) == 1) { if (i <= column) left = 1; if (i >= column) right = 1; }
            if (left + right == 2) c = over(c, float3(0.93, 0.97, 0.85), 1);
        }
        if (((bits >> column) & 1) == 1) c = over(c, ink, square);
    }
    c = over(c, ink, square * inside * step(abs(q.y + 0.375), pixel * 0.5));
    for (int i = 0; i < 2; i++) {
        float n = float(i), rise = fract(t * 0.6 + n * 0.5 + id * 0.3);
        float2 m = floor(float2(q.x / pixel - (i == 0 ? -10.0 : 6.0), (q.y - 0.02 - rise * 0.3) / pixel));
        if (m.x >= 0 && m.x < 4 && m.y >= 0 && m.y < 5 && ((note[4 - int(m.y)] >> (3 - int(m.x))) & 1) == 1) c = over(c, ink, square * inside * smoothstep(0.25, 0.6, loud) * (1 - rise * 0.6));
    }
    return done(c);
}
