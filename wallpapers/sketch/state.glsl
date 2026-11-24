// The tool, and what the pointer draws in this frame. Every texel works out
// the whole state, and keeps its own part (see common.glsl).
// iChannel0 = this buffer, iChannel1 = the keyboard.

float pressed(int code) {
    return texelFetch(iChannel1, ivec2(code, 1), 0).x;
}

float held(int code) {
    return texelFetch(iChannel1, ivec2(code, 0), 0).x;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 res = iImageResolution.xy;
    vec4 tool = state(iChannel0, 0);
    vec4 drag = state(iChannel0, 1);
    vec4 flags = state(iChannel0, 2);
    vec4 pen = state(iChannel0, 3);
    if (iFrame == 0) {
        tool = vec4(float(PEN), 0.0, 1.0, 0.0);
        drag = vec4(0.0);
        flags = vec4(0.0);
        pen = vec4(0.0);
    }
    bool drawing = flags.x > 0.5;
    flags = vec4(0.0);
    pen.xy = vec2(0.0);
    bool down = iMouse.z > 0.0;
    bool shift = held(16) > 0.5;

    // The keys of Excalidraw, while nothing is being drawn.
    if (!drawing) {
        if (pressed(80) > 0.5 || pressed(88) > 0.5 || pressed(49) > 0.5) tool.x = float(PEN);
        if (pressed(76) > 0.5 || pressed(50) > 0.5) tool.x = float(LINE);
        if (pressed(65) > 0.5 || pressed(51) > 0.5) tool.x = float(ARROW);
        if (pressed(82) > 0.5 || pressed(52) > 0.5) tool.x = float(RECTANGLE);
        if (pressed(68) > 0.5 || pressed(53) > 0.5) tool.x = float(DIAMOND);
        if (pressed(79) > 0.5 || pressed(54) > 0.5) tool.x = float(ELLIPSE);
        if (pressed(69) > 0.5 || pressed(55) > 0.5) tool.x = float(ERASER);
        if (pressed(70) > 0.5) tool.w = mod(tool.w + 1.0, 3.0);
        if (pressed(90) > 0.5) flags.w = 1.0;
    }
    int kind = int(tool.x);

    // iMouse.w is positive only on the frame of a click. A short click can
    // end before that frame, and then iMouse.z is negative.
    if (iMouse.w > 0.0) {
        vec2 at = abs(iMouse.zw);
        int hit = buttonAt(at, res);
        if (hit >= 0) {
            if (hit < TOOLS) tool.x = float(hit);
            else if (hit < FIRST_WIDTH) tool.y = float(hit - FIRST_COLOR);
            else if (hit < FILL) tool.z = float(hit - FIRST_WIDTH);
            else if (hit == FILL) tool.w = mod(tool.w + 1.0, 3.0);
            else if (hit == UNDO) flags.w = 1.0;
            else {
                flags.z = 1.0;
                pen.y = 1.0;
            }
        } else if (toolbar(at, res) > 0.0) {
            // A drag starts, and the page is saved, for undo.
            flags.x = 1.0;
            pen.y = 1.0;
            drag = vec4(at, at);
            if (kind == PEN || kind == ERASER) {
                pen.x = 1.0;
                pen.zw = at;
            }
        }
    } else if (down && drawing) {
        flags.x = 1.0;
        if (kind == PEN || kind == ERASER) {
            pen.x = 1.0;
            pen.zw = drag.zw;
            drag.zw = iMouse.xy;
        } else {
            drag.zw = shift ? constrain(kind, drag.xy, iMouse.xy) : iMouse.xy;
        }
    } else if (drawing && isShape(kind)) {
        // The button went up: the shape goes on the page, if it has a size.
        flags.y = length(drag.zw - drag.xy) > 3.0 ? 1.0 : 0.0;
    }

    int i = int(fragCoord.x);
    fragColor = i == 0 ? tool : (i == 1 ? drag : (i == 2 ? flags : pen));
}
