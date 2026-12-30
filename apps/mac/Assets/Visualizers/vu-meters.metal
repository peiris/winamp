// The canvas holds where both needles are and how fast they move. finish() draws the meters.
float loudness(constant Sound &sound, Pictures from, bool right) {
    float sum = 0;
    for (int i = 0; i < 64; i++) {
        float2 value = pastWave(sound, from, (i + 0.5) / 64, 0);
        sum += right ? value.y * value.y : value.x * value.x;
    }
    float level = 10 * log10(sum / 64 + 1e-6) + 14;
    return clamp((level + 22) / 25, 0.0, 1.08);
}
float4 visual(float2 uv, constant Sound &sound, Pictures from) {
    float4 state = from.last.read(uint2(0));
    float2 target = float2(loudness(sound, from, false), loudness(sound, from, true));
    float2 speed = state.zw + (target - state.xy) * 160 * sound.step - state.zw * min(1.0, 19 * sound.step);
    return float4(clamp(state.xy + speed * sound.step, 0.0, 1.1), speed);
}

float mark(float2 p, float angle, float inner, float outer, float wide) {
    float2 way = float2(sin(angle), -cos(angle));
    float along = dot(p, way), across = abs(dot(p, float2(way.y, -way.x)));
    float soft = 0.004;
    return smoothstep(wide + soft, wide, across) * step(inner, along) * step(along, outer);
}
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float4 state = from.last.read(uint2(0));
    bool wide = sound.aspect > 1;
    bool right = wide ? uv.x > 0.5 : uv.y > 0.5;
    float2 cell = wide ? float2(fract(uv.x * 2), uv.y) : float2(uv.x, fract(uv.y * 2));
    float shape = wide ? sound.aspect / 2 : sound.aspect * 2;
    float fit = max(1.0, 1.5 / shape);
    float2 p = (cell - 0.5) * float2(shape, 1) * fit;
    float2 edge = abs(p) - float2(0.66, 0.42);
    float outside = length(max(edge, 0.0)) + min(max(edge.x, edge.y), 0.0);
    if (outside > 0.03) return float4(float3(0.05) + 0.03 * smoothstep(0.1, 0.03, outside), 1);
    if (outside > 0) return float4(mix(float3(0.32), float3(0.1), outside / 0.03), 1);

    float3 color = mix(float3(1, 0.9, 0.66), float3(0.86, 0.6, 0.28), smoothstep(0.0, 0.85, length(p - float2(0, 0.05))));
    float2 q = p - float2(0, 0.42);
    float r = length(q), angle = atan2(q.x, -q.y);
    const float reach = 0.86, zero = 22.0 / 25;
    float x = angle / reach * 0.5 + 0.5;
    float3 ink = float3(0.1, 0.07, 0.05), red = float3(0.78, 0.08, 0.05);
    if (x > 0 && x < 1) {
        float arc = smoothstep(0.006, 0.002, abs(r - 0.62));
        color = mix(color, x > zero ? red : ink, arc);
        if (x > zero) color = mix(color, red, smoothstep(0.016, 0.012, abs(r - 0.642)));
    }
    const float marks[11] = {-20, -10, -7, -5, -3, -2, -1, 0, 1, 2, 3};
    for (int i = 0; i < 11; i++) {
        float place = (marks[i] + 22) / 25;
        color = mix(color, marks[i] > 0 ? red : ink, mark(q, (place * 2 - 1) * reach, 0.62, i % 2 ? 0.69 : 0.72, 0.004));
    }
    float needle = ((right ? state.y : state.x) * 2 - 1) * reach;
    color *= 1 - 0.3 * mark(q - float2(0.012, 0.014), needle, 0.05, 0.7, 0.008);
    color = mix(color, float3(0.05), mark(q, needle, 0, 0.7, 0.0045));
    color = mix(color, float3(0.12), smoothstep(0.105, 0.1, r));
    float lamp = smoothstep(0.035, 0.028, length(p - float2(0.55, 0.3)));
    color = mix(color, (right ? state.y : state.x) > zero ? float3(1, 0.15, 0.1) : float3(0.35, 0.08, 0.06), lamp);
    return float4(color * (1.05 - 0.25 * smoothstep(-0.05, 0.0, outside)), 1);
}
