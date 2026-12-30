float4 visual(float2 uv, constant Sound &sound, Pictures from) { return float4(0); }

constant float pipes = 14;
constant float joints = 20;
constant uint perJoint = 648;

float3 step3(float axis, float sign) { return axis < 0.5 ? float3(sign, 0, 0) : axis < 1.5 ? float3(0, sign, 0) : float3(0, 0, sign); }

// Every pipe walks through a grid, turns at each joint, and starts over somewhere else.
Dot point(uint n, constant Sound &sound, Pictures from) {
    Dot dot;
    dot.place = float4(2, 2, 2, 1);
    dot.size = 0;
    float joint = float((n / perJoint) % uint(joints)), pipe = float(n / perJoint / uint(joints));
    uint part = n % perJoint;
    float life = sound.time * 0.045 + fract(pipe * 0.6180339) + 0.35, age = fract(life), seed = floor(life) * 17 + pipe * 131;
    float head = age * 1.75 * joints, tail = (age - 0.62) * 2.7 * joints;
    if (joint > head || joint < tail - 1) return dot;

    float3 room = float3(floor(4.1 * max(1.0, sound.aspect)), 3, 2);
    float3 at = floor((float3((fmod(pipe * 5, pipes) + random(seed + 1)) / pipes, random(seed + 2), random(seed + 3)) * 2 - 1) * room + 0.5);
    float3 shift = (float3(random(pipe + 0.2), random(pipe + 0.5), random(pipe + 0.8)) - 0.5) * 0.62;
    float axis = floor(random(seed + 4) * 3), before = axis;
    float3 way = float3(0), next = at;
    for (int i = 0; i <= int(joint); i++) {
        float roll = random(seed + 10 + float(i) * 3.3);
        before = axis;
        axis = fmod(axis + 1 + step(0.5, roll), 3.0);
        float turn = random(seed + 11 + float(i) * 3.3) > 0.5 ? 1.0 : -1.0;
        float far = 1 + floor(random(seed + 12 + float(i) * 3.3) * 2.6);
        at = next;
        float here = metal::dot(at, step3(axis, 1)), wall = metal::dot(room, step3(axis, 1));
        if (abs(here + turn * far) > wall) turn = -turn;
        if (abs(here + turn * far) > wall) far = 1;
        way = step3(axis, turn);
        next = at + way * far;
    }
    float grown = clamp(head - joint, 0.0, 1.0), eaten = clamp(tail - joint, 0.0, 1.0);
    float pitch = 0.04 + 0.86 * fmod(pipe * 3, pipes) / pipes;
    float3 p, face;
    float loud, pi2 = 6.2831853;
    float3 a = way.yzx, b = way.zxy;
    if (part < 288) {
        uint side = part / 6 % 12, ring = part / 72, corner = part % 6;
        float2 square = float2(corner == 1 || corner == 2 || corner == 4, corner == 2 || corner == 4 || corner == 5);
        float along = mix(eaten, grown, (float(ring) + square.y) / 4), angle = (float(side) + square.x) / 12 * pi2;
        float2 heard = past(sound, from, pitch, (head - joint - along) * 0.11);
        loud = smoothstep(0.1, 0.9, max(heard.x, heard.y));
        face = a * cos(angle) + b * sin(angle);
        p = mix(at, next, along) + face * (0.15 + 0.17 * loud);
    } else {
        if (eaten > 0.02) return dot;
        uint ball = part - 288, corner = ball % 6;
        float2 square = float2(corner == 1 || corner == 2 || corner == 4, corner == 2 || corner == 4 || corner == 5);
        float turn = (float(ball / 6 % 10) + square.x) / 10 * pi2, high = (float(ball / 60) + square.y) / 6 * 3.1415927;
        float2 heard = past(sound, from, pitch, (head - joint) * 0.11);
        loud = smoothstep(0.1, 0.9, max(heard.x, heard.y));
        face = float3(cos(turn) * sin(high), cos(high), sin(turn) * sin(high));
        p = at + face * (0.225 + 0.2 * loud) * smoothstep(0.0, 0.3, head - joint);
    }
    p += shift;
    float orbit = 0.4 * sin(sound.time * 0.13), zoom = min(1.0, sound.aspect);
    float3 eye = float3(sin(orbit) * 8.6, 1.0 + 0.6 * sin(sound.time * 0.09), -cos(orbit) * 8.6) / zoom;
    dot.place = camera(sound, p, eye, float3(0));
    dot.color = float4(face, pipe);
    dot.uv = float2(loud, clamp((length(p - eye) * zoom - 6.5) / 7, 0.0, 1.0));
    dot.size = 1;
    return dot;
}
float4 paint(Dot dot, constant Sound &sound, Pictures from) {
    float3 n = normalize(dot.color.xyz);
    float pipe = fmod(floor(dot.color.w + 0.5), 7.0), orbit = 0.4 * sin(sound.time * 0.13);
    float3 c = float3(0.93, 0.16, 0.13);
    if (pipe > 0.5) c = float3(0.02, 0.62, 0.64);
    if (pipe > 1.5) c = float3(1.0, 0.8, 0.08);
    if (pipe > 2.5) c = float3(0.13, 0.2, 0.86);
    if (pipe > 3.5) c = float3(0.13, 0.68, 0.2);
    if (pipe > 4.5) c = float3(0.8, 0.82, 0.86);
    if (pipe > 5.5) c = float3(0.95, 0.42, 0.08);
    float3 look = normalize(float3(-sin(orbit), -0.13, cos(orbit)));
    float3 side = float3(cos(orbit), 0, sin(orbit));
    float3 sun = normalize(side * -0.55 + float3(0, 0.75, 0) - look * 0.6);
    float3 mirror = reflect(look, n);
    float light = max(0.0, metal::dot(n, sun)), rim = pow(1 - max(0.0, -metal::dot(n, look)), 3.0);
    float sky = 0.5 + 0.5 * n.y;
    float3 ink = c * (0.2 + 0.18 * sky + 0.78 * light) + c * dot.uv.x * 0.3;
    float2 pane = float2(metal::dot(mirror, side) + 0.62, mirror.y - 0.62);
    float window = smoothstep(0.2, 0.15, abs(pane.x)) * smoothstep(0.23, 0.17, abs(pane.y)) * smoothstep(0.012, 0.035, min(abs(pane.x), abs(pane.y)));
    ink += 0.8 * window + 0.5 * pow(max(0.0, metal::dot(mirror, sun)), 60.0);
    ink += mix(float3(0.95, 0.92, 0.82), c, 0.35) * rim * (0.25 + 0.4 * sky);
    ink = mix(ink, ink * 0.5 + float3(0.2, 0.19, 0.16), dot.uv.y * 0.65);
    return float4(max(ink, 0.004), 1);
}
float4 finish(float2 uv, constant Sound &sound, Pictures from) {
    float2 dot = float2(1 / sound.width, 1 / sound.height);
    float3 c = float3(0);
    float cover = 0, shade = 0;
    for (int i = 0; i < 4; i++) {
        float2 at = uv + dot * 0.5 * float2(i == 0 || i == 2 ? 1.0 : -1.0, i < 2 ? 1.0 : -1.0);
        float3 seen = from.last.sample(smooth, at).rgb;
        c += seen * 0.25;
        cover += 0.25 * smoothstep(0.0, 0.004, max(seen.r, max(seen.g, seen.b)));
    }
    for (int i = 0; i < 12; i++) {
        float angle = float(i) * 2.4, far = 0.006 + 0.0042 * float(i);
        float3 seen = from.last.sample(smooth, uv - float2(0.03 / sound.aspect, 0.045) + float2(cos(angle) / sound.aspect, sin(angle)) * far).rgb;
        shade += step(0.003, max(seen.r, max(seen.g, seen.b))) / 12;
    }
    return float4(c, 1 + max(cover, 0.42 * shade));
}
