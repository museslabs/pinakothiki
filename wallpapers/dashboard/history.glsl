// The load of the last minute, for the laptop's screen: a texel every half
// second, the oldest at the left. iChannel0 is this buffer, iChannel1 the state.

const float EVERY = 0.5;

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    int i = int(fragCoord.x);
    int last = HISTORY - 1;
    float now = clamp(slot(iChannel1, 0).z, 0.0, 1.2);
    if (iFrame == 0) {
        fragColor = vec4(clamp(readings().x, 0.0, 1.2), 0.0, 0.0, 1.0);
        return;
    }
    // A new sample when the clock crosses a half second: everything moves one
    // to the left, and the newest goes in at the right.
    bool tick = floor(iTime / EVERY) != floor((iTime - iTimeDelta) / EVERY);
    if (tick) {
        fragColor = i == last ? vec4(now, 0.0, 0.0, 1.0) : texelFetch(iChannel0, ivec2(i + 1, 0), 0);
    } else {
        fragColor = texelFetch(iChannel0, ivec2(i, 0), 0);
        // The newest follows the load until the next tick, so the line is live.
        if (i == last) {
            fragColor.x = now;
        }
    }
}
