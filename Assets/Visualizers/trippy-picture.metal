// Turns and folds the cover of the song. Without a cover, hasCover is 0 and the picture is the app's icon.
float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    float2 shape = float2(sound.aspect, 1), p = (uv - 0.5) * shape;
    float t = sound.time, r = length(p);
    float spin = 0.5 * sin(t * 0.23) + 0.35 * sin(r * 5 - t * 1.4) * (0.3 + sound.mid);
    float zoom = 0.85 + 0.35 * sin(t * 0.31) - 0.25 * sound.bass - 0.1 * sound.beat;
    float c = cos(spin), s = sin(spin);
    float2 q = float2(c * p.x - s * p.y, s * p.x + c * p.y) * zoom;
    q += 0.05 * sound.treble * float2(sin(p.y * 22 + t * 5), cos(p.x * 22 - t * 4));
    float2 at = q + 0.5 + 0.12 * float2(sin(t * 0.37), cos(t * 0.29));
    float3 color = float3(0);
    for (int i = 0; i < 5; i++) color += from.cover.sample(smooth, at + q * (i - 2) * 0.03 * sound.beat).rgb / 5;
    float3 swapped = mix(color, color.gbr, 0.5 + 0.5 * sin(t * 0.4 + r * 3));
    float2 back = (uv - 0.5) * (0.98 - 0.02 * sound.beat) + 0.5;
    return float4(mix(swapped, from.last.sample(smooth, back).rgb, 0.72), 1);
}
