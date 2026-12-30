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

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    const float gap = 0.026;
    float2 id = floor(p / gap), at = (id + 0.5) * gap, q = p - at;
    float t = sound.time;
    float blink = smoothstep(0.035, 0.0, abs(fract(t * 0.21) - 0.5)), open = clamp(1 - blink - 0.25 * sound.beat, 0.08, 1.0);
    float2 look = float2(0.04 * sin(t * 0.8), 0.02 * cos(t * 1.1));
    float2 eye = float2(abs(at.x - look.x) - 0.27, at.y - 0.13 - look.y);
    float glow = smoothstep(gap * 0.7, -gap * 0.5, box(eye, float2(0.082, 0.135 * open + 0.01), 0.07));
    float spark = smoothstep(gap, 0.0, length(eye - float2(-0.02, 0.05)) - 0.02) * step(0.5, open);
    float reach = 0.42, along = at.x / reach;
    float talk = wave(sound, clamp(along * 0.5 + 0.5, 0.0, 1.0)) * 0.3 * (1 - along * along), smile = 0.05 * along * along;
    float mouth = smoothstep(gap * 1.1, gap * 0.3, abs(at.y + 0.26 - smile - talk)) * step(abs(along), 1.0);
    float side = clamp(abs(at.x) / (sound.aspect * 0.5), 0.0, 1.0), loud = band(sound, side);
    float edgeBars = step(0.62, abs(at.x)) * step(abs(at.y), loud * 0.42);
    float on = max(max(glow, mouth), 0.55 * edgeBars);
    float ripple = 0.1 * smoothstep(0.05, 0.0, abs(length(at) - (1 - sound.beat) * 1.4)) * sound.beat;
    float3 ink = mix(float3(0.16, 0.62, 0.82), float3(0.55, 0.92, 1), on);
    ink = mix(ink, float3(1), spark * glow);
    float size = gap * (0.16 + 0.28 * on), d = length(q) - size;
    float power = 0.2 + 0.8 * on + ripple;
    float visor = box(p, float2(sound.aspect * 0.5 - 0.03, 0.47), 0.16);
    float4 c = float4(0);
    c = over(c, float3(0.62, 0.68, 0.74), edge(visor - 0.012, sound));
    c = over(c, mix(float3(0.02, 0.03, 0.05), float3(0.07, 0.1, 0.14), clamp(p.y + 0.5, 0.0, 1.0)), edge(visor, sound));
    float inside = edge(visor + 0.03, sound);
    return done(shine(c, inside * (ink * power * edge(d, sound) + ink * on * 0.22 * exp(-max(d, 0.0) * 90))));
}
