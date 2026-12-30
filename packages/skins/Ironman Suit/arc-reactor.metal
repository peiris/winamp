float2 place(float2 uv, constant Sound &sound) { return float2((uv.x - 0.5) * sound.aspect, 0.5 - uv.y); }
float edge(float d, constant Sound &sound) { return clamp(0.5 - d * sound.height, 0.0, 1.0); }
float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 p = place(uv, sound);
    float r = length(p), t = sound.time, angle = atan2(p.y, p.x) / 6.2831853 + 0.5;
    float3 ice = float3(0.48, 0.86, 1), gold = float3(1, 0.79, 0.3), light = float3(0);
    float core = 0.075 + 0.025 * sound.beat;
    light += mix(float3(1), ice, smoothstep(0.0, core * 1.6, r)) * exp(-max(r - core, 0.0) * 17) * (0.75 + 0.5 * sound.bass);
    light += ice * smoothstep(0.005, 0.0, abs(r - 0.15)) + ice * smoothstep(0.004, 0.0, abs(r - 0.345));
    float at = angle * 10 + t * 0.12, id = floor(at), inside = abs(fract(at) - 0.5);
    float loud = sound.levels[int(fmod(id + 20, 10.0)) * 2];
    float coil = max(abs(r - 0.247) - 0.062, (inside - 0.36) * r * 0.62);
    light += mix(ice * 0.32, float3(0.93, 1, 1), loud) * (0.4 + loud) * edge(coil, sound) + ice * loud * 0.4 * exp(-max(coil, 0.0) * 42);
    light -= 0.35 * edge(abs(fract((r - 0.185) / 0.021) - 0.5) * 0.021 - 0.002, sound) * edge(coil, sound);
    float tick = angle * 90 - t * 0.7, mark = floor(tick), high = band(sound, abs(fract(mark / 90) * 2 - 1));
    float bar = max(max(0.372 - r, r - 0.378 - 0.1 * high), (abs(fract(tick) - 0.5) - 0.24) * r * 0.07);
    light += mix(gold, float3(1, 0.95, 0.75), high) * edge(bar, sound) * (0.45 + 0.7 * high);
    float side = abs(p.x) - 0.56;
    if (side > 0) {
        float x = clamp(side / (sound.aspect * 0.5 - 0.6), 0.0, 1.0), y = wave(sound, uv.x) * 0.16;
        light += ice * (smoothstep(0.009, 0.0, abs(p.y - y)) + 0.25 * exp(-abs(p.y - y) * 40)) * (1 - x * x);
        float row = floor(p.y / 0.035), q = abs(fract(p.y / 0.035) - 0.5), span = 0.06 + 0.4 * band(sound, clamp(abs(row) / 13, 0.0, 1.0));
        light += gold * step(q, 0.22) * step(x, span) * step(abs(p.y), 0.4) * 0.38;
    }
    float sweep = fract(angle - t * 0.13);
    light += ice * 0.16 * pow(sweep, 5.0) * step(r, 0.46) * step(0.15, r);
    return float4(light, 1);
}
