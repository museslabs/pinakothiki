// The needles, and the readings, eased (see common.glsl for the texels).
//
// A needle moves like a real one: a spring pulls it to its reading, so it
// swings a little past it and settles. When the dashboard starts, the needles
// sweep to the end of their dials and back, as a car's do. With more load than
// cores, the processor needle bounces off the end like a rev limiter.

vec2 spring(vec2 needle, float target, float dt) {
    const float stiffness = 60.0;
    const float damping = 10.5;
    for (int i = 0; i < 4; i++) {
        float h = dt * 0.25;
        needle.y += (stiffness * (target - needle.x) - damping * needle.y) * h;
        needle.x += needle.y * h;
    }
    return needle;
}

float ease(float from, float to, float dt, float seconds) {
    return mix(from, to, 1.0 - exp(-dt / seconds));
}

float modeOf(float load) {
    return step(0.25, load) + step(0.55, load) + step(0.85, load);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    int i = int(fragCoord.x);
    float dt = clamp(iTimeDelta, 0.0, 0.1);
    vec3 r = readings();
    bool hasBattery = iBattery.w > 0.5;
    vec4 s0 = slot(iChannel0, 0);
    vec4 s1 = slot(iChannel0, 1);
    vec4 s2 = slot(iChannel0, 2);
    vec4 s3 = slot(iChannel0, 3);
    vec4 s4 = slot(iChannel0, 4);
    vec4 s5 = slot(iChannel0, 5);
    if (iFrame == 0) {
        s0 = vec4(0.0, 0.0, r.x, r.z);
        s1 = vec4(0.0, 0.0, r.y, iBattery.x);
        s2 = vec4(0.0);
        s3 = vec4(0.0);
        s4 = vec4(iBattery.y, iBattery.z, smoothstep(1.0, 1.08, r.x), step(1.0, r.z));
        s5 = vec4(modeOf(r.x), step(0.0, r.y), iBattery.w, 0.0);
    }

    // The readings, eased, for the colors and the numbers.
    s0.z = ease(s0.z, r.x, dt, 0.8);
    s0.w = r.z > 0.0 ? (s0.w > 0.0 ? ease(s0.w, r.z, dt, 1.2) : r.z) : 0.0;
    s1.z = r.y >= 0.0 ? (s1.z >= 0.0 ? ease(s1.z, r.y, dt, 0.8) : r.y) : -1.0;
    s1.w = ease(s1.w, iBattery.x, dt, 0.6);
    s4 = vec4(ease(s4.x, iBattery.y, dt, 0.4), ease(s4.y, iBattery.z, dt, 0.4),
        ease(s4.z, smoothstep(1.0, 1.08, r.x), dt, 0.5), ease(s4.w, step(1.0, r.z), dt, 0.4));
    s5.x = ease(s5.x, modeOf(s0.z), dt, 0.35);
    s5.y = ease(s5.y, step(0.0, r.y), dt, 0.4);
    s5.z = ease(s5.z, iBattery.w, dt, 0.4);

    // Where each needle wants to be, from 0 to 1 on its dial.
    float cpu = clamp(r.x, 0.0, 1.0);
    // The limiter: past full load the needle hits the end and drops back.
    cpu = mix(cpu, 1.025 - 0.07 * step(0.5, fract(iTime * 4.5)), s4.z);
    float memory = max(r.y, 0.0);
    float heat = r.z > 0.0 ? clamp((r.z - 30.0) / 80.0, 0.0, 1.0) : 0.0;
    float charge = hasBattery ? clamp(iBattery.x, 0.0, 1.0) : 0.0;
    // The sweep when the dashboard starts.
    float sweep = smoothstep(0.1, 0.9, iTime) * (1.0 - smoothstep(1.05, 2.0, iTime));
    cpu = mix(cpu, 1.0, sweep);
    memory = mix(memory, 1.0, sweep);
    heat = mix(heat, 1.0, sweep);
    charge = mix(charge, 1.0, sweep);
    s0.xy = spring(s0.xy, cpu, dt);
    s1.xy = spring(s1.xy, memory, dt);
    s2.xy = spring(s2.xy, heat, dt);
    s2.zw = spring(s2.zw, charge, dt);

    // The fans spin up with the load and the heat, the floor goes by faster
    // with the load, and the charge pulses through the cells.
    float stress = max(clamp(s0.z, 0.0, 1.0), s0.w > 0.0 ? heatStress(s0.w) : 0.0);
    s3.x = mod(s3.x + dt * TAU * (0.35 + 4.5 * stress * stress), TAU);
    s3.y = fract(s3.y + dt * (0.05 + 0.9 * clamp(s0.z, 0.0, 1.2)));
    s3.z = fract(s3.z + dt * 0.45);

    // Filled a slot at a time: Mali's compiler refuses the constructor
    // vec4[6](...) with "no default precision defined for variable".
    highp vec4 s[6];
    s[0] = s0;
    s[1] = s1;
    s[2] = s2;
    s[3] = s3;
    s[4] = s4;
    s[5] = s5;
    fragColor = s[clamp(i, 0, 5)];
}
