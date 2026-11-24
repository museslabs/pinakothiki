// The drawing: the last frame of it, with what was drawn in this frame on
// top. rgb = the color, a = how much is drawn there.
// iChannel0 = the page itself, iChannel1 = the state, iChannel2 = the page
// before the last thing drawn.

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 res = iResolution.xy;
    vec4 page = texelFetch(iChannel0, ivec2(fragCoord), 0);
    vec4 tool = state(iChannel1, 0);
    vec4 drag = state(iChannel1, 1);
    vec4 flags = state(iChannel1, 2);
    vec4 pen = state(iChannel1, 3);
    if (iFrame == 0 || flags.z > 0.5) {
        page = vec4(0.0);
    }
    if (flags.w > 0.5) {
        page = texelFetch(iChannel2, ivec2(fragCoord), 0);
    }
    int kind = int(tool.x);
    float w = strokeWidth(int(tool.z), res);
    vec3 ink = inkColor(int(tool.y), iColorScheme);

    if (pen.x > 0.5) {
        float d = segment(fragCoord, pen.zw, drag.zw);
        if (kind == ERASER) {
            float r = w * 3.0 + 6.0 * scaleOf(res);
            page.a *= smoothstep(r - 1.0, r + 1.0, d);
        } else {
            page = over(page, ink, smoothstep(w * 0.5 + 0.8, w * 0.5 - 0.8, d));
        }
    }
    if (flags.y > 0.5) {
        vec2 a = shapeInk(kind, fragCoord, drag.xy, drag.zw, w, int(tool.w), res);
        vec3 fill = tool.w > 1.5 ? mix(ink, paperColor(iColorScheme), 0.72) : ink;
        page = over(page, fill, a.y);
        page = over(page, ink, a.x);
    }
    fragColor = page;
}
