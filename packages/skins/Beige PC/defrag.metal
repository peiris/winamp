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
    float across = floor(sound.aspect * 0.96 / 0.043), down = 19;
    float2 size = float2(sound.aspect * 0.96 / across, 0.94 / down);
    float2 at = (p + float2(sound.aspect * 0.48, -0.47)) * float2(1, -1) / size, id = floor(at);
    if (id.x < 0 || id.y < 0 || id.x >= across || id.y >= down) return done(c);
    float2 q = (fract(at) - 0.5) * size;
    float order = id.y * across + id.x, head = fract(sound.time * 0.05) * across * down;
    float2 loud = past(sound, from, 0.02 + 0.8 * id.x / across, id.y * 0.16);
    float value = max(loud.x, loud.y) * (0.75 + 0.45 * random(order + 1));
    float3 cell = float3(0.09, 0.17, 0.72);
    if (value > 0.16) cell = float3(0.37, 0.95, 0.96);
    if (value > 0.44) cell = float3(1, 0.94, 0.35);
    if (value > 0.68) cell = float3(1, 0.42, 0.35);
    float write = floor(head) - order;
    if (write >= 0 && write < 5) cell = float3(1);
    float d = box(q, size * 0.5 - 0.004, 0.002);
    c = over(c, float3(0.03, 0.06, 0.32), edge(box(q - float2(0.002, -0.002), size * 0.5 - 0.004, 0.002), sound));
    c = over(c, cell * (0.86 + 0.28 * smoothstep(-0.02, 0.02, q.y - q.x)), edge(d, sound));
    c = over(c, float3(0.02, 0.05, 0.3), edge(box(q, float2(0.004), 0.001), sound) * step(random(order + 90), 0.25));
    return done(c);
}
