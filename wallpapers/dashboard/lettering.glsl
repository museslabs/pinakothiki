// The lettering that doesn't change, drawn once: the numbers round the
// dials, the names of the readings, and the warning lights while they're off.
// The rest of the dashboard changes, and image.glsl draws it every frame. The
// color is premultiplied by the coverage, which is in alpha.
// iChannel0 = labels.png.

void put(inout vec4 o, float d, vec3 color, float alpha) {
    float a = clamp(0.5 - d, 0.0, 1.0) * alpha;
    o = o * (1.0 - a) + vec4(color, 1.0) * a;
}

// The numbers of a dial, every 20.
void numbers(inout vec4 o, vec2 p, vec2 c) {
    vec2 q = p - c;
    float rr = length(q) / R;
    if (rr < 0.55 || rr > 0.82) {
        return;
    }
    float j = floor(clamp(along(q), 0.0, 1.0) * 5.0 + 0.5);
    float cap = atLeast(0.0108, 5.0);
    vec2 at = c + toward(j / 5.0) * R * 0.69 - vec2(0.0, 0.5 * cap);
    int g[8] = int[8](0, 0, 0, 0, 0, 0, 0, 0);
    int n = digits(g, 0, int(j) * 20, 1);
    put(o, text(p, g, n, at, cap, 0.5, 0.0, true), vec3(0.44, 0.47, 0.53), 1.0);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 p = place(fragCoord);
    vec4 o = vec4(0.0);
    vec3 name = vec3(0.56, 0.6, 0.67);
    vec3 quiet = vec3(0.38, 0.41, 0.47);

    numbers(o, p, gLeft);
    numbers(o, p, gRight);
    float label = atLeast(0.0098, 5.0);
    float note = atLeast(0.0085, 4.5);
    put(o, word(p, W_CPU, gLeft + vec2(0.0, 0.052), label, 0.5, 3.0), name, 1.0);
    put(o, word(p, W_MEMORY, gRight + vec2(0.0, 0.052), label, 0.5, 3.0), name, 1.0);
    put(o, word(p, W_LOAD, gLeft + vec2(-0.005, -0.06), note, 1.0, 3.0), quiet, 1.0);
    put(o, word(p, W_IN_USE, gRight + vec2(0.0, -0.06), note, 0.5, 3.0), quiet, 1.0);
    put(o, word(p, W_TRIP, vec2(-0.005, -0.447), note, 1.0, 3.0), quiet, 1.0);

    // The warning lights, off: only a ghost of each.
    vec3 ghost = vec3(0.5, 0.55, 0.62);
    put(o, icon(p, I_ENGINE, vec2(-LIGHTS.y, LIGHTS_Y), LIGHT_SIZE * 0.85, 2.0), ghost, 0.09);
    put(o, icon(p, I_HOT, vec2(-LIGHTS.x, LIGHTS_Y), LIGHT_SIZE, 2.0), ghost, 0.09);
    put(o, icon(p, I_MEMORY, vec2(LIGHTS.x, LIGHTS_Y), LIGHT_SIZE * 0.85, 2.0), ghost, 0.09);
    put(o, icon(p, I_BATTERY, vec2(LIGHTS.y, LIGHTS_Y), LIGHT_SIZE, 2.0), ghost, 0.09);

    fragColor = o;
}
