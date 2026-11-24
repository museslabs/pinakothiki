// The page with a faint grid of dots, the drawing on it, the shape that is
// being dragged, the toolbar, and the pointer.
// iChannel0 = the drawing (page.glsl), iChannel1 = the state.

float fill(float d) {
    return clamp(0.5 - d, 0.0, 1.0);
}

vec2 rot(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// The icon of button `i`, as a distance, `d` from its middle, `r` its radius.
float icon(int i, vec2 d, float r, float lw, int fillMode) {
    if (i == PEN) {
        float x = clamp(d.x, -0.6 * r, 0.6 * r);
        return length(vec2(d.x - x, d.y - 0.32 * r * sin(x / r * 4.5))) - lw;
    }
    if (i == LINE) return segment(d, vec2(-0.55, -0.55) * r, vec2(0.55, 0.55) * r) - lw;
    if (i == ARROW) {
        float a = segment(d, vec2(-0.55, -0.55) * r, vec2(0.55, 0.55) * r);
        a = min(a, segment(d, vec2(0.55, 0.55) * r, vec2(0.55, 0.1) * r));
        a = min(a, segment(d, vec2(0.55, 0.55) * r, vec2(0.1, 0.55) * r));
        return a - lw;
    }
    if (i == RECTANGLE) return abs(roundedBox(d, vec2(0.55 * r), 0.15 * r)) - lw;
    if (i == DIAMOND) return abs(rhombus(d, vec2(0.65 * r))) - lw;
    if (i == ELLIPSE) return abs(length(d) - 0.6 * r) - lw;
    if (i == ERASER) {
        vec2 e = rot(d, -0.6);
        return abs(roundedBox(e, vec2(0.62 * r, 0.32 * r), 0.1 * r)) - lw;
    }
    if (i == FILL) {
        float box = roundedBox(d, vec2(0.55 * r), 0.15 * r);
        float shape = abs(box) - lw;
        if (fillMode == 1) {
            float line = abs(fract(dot(d, vec2(0.656, 0.755)) / (0.35 * r)) - 0.5) * 0.35 * r - lw * 0.6;
            shape = min(shape, max(line, box));
        } else if (fillMode == 2) {
            shape = min(shape, box);
        }
        return shape;
    }
    if (i == UNDO) {
        float arc = abs(length(d - vec2(0.05, -0.05) * r) - 0.45 * r) - lw;
        arc = max(arc, -(d.y + 0.05 * r) + min(d.x + 0.05 * r, 0.0) * 10.0);
        vec2 tip = vec2(-0.4, -0.05) * r;
        arc = min(arc, segment(d, tip, tip + vec2(-0.25, 0.25) * r) - lw);
        arc = min(arc, segment(d, tip, tip + vec2(0.25, 0.25) * r) - lw);
        return arc;
    }
    // Clear: a bin.
    float bin = abs(roundedBox(d - vec2(0.0, -0.1 * r), vec2(0.4 * r, 0.45 * r), 0.08 * r)) - lw;
    bin = min(bin, segment(d, vec2(-0.6, 0.48) * r, vec2(0.6, 0.48) * r) - lw);
    bin = min(bin, segment(d, vec2(-0.15, 0.62) * r, vec2(0.15, 0.62) * r) - lw);
    return bin;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 res = iResolution.xy;
    vec2 p = fragCoord;
    float dark = iColorScheme;
    float scale = scaleOf(res);
    vec4 tool = state(iChannel1, 0);
    vec4 drag = state(iChannel1, 1);
    vec4 flags = state(iChannel1, 2);
    int kind = int(tool.x);
    vec3 ink = inkColor(int(tool.y), dark);
    float w = strokeWidth(int(tool.z), res);

    // The page, with a dot every 24 pixels, to line diagrams up with.
    vec3 paper = paperColor(dark);
    vec3 col = paper;
    vec2 cell = mod(p, 24.0 * scale) - 12.0 * scale;
    col = mix(col, mix(vec3(0.8), vec3(0.24), dark), fill(length(cell) - 1.0 * scale) * 0.8);

    vec4 page = texelFetch(iChannel0, ivec2(p), 0);
    col = mix(col, page.rgb, page.a);

    // The shape under the pointer, until the button goes up.
    if (flags.x > 0.5 && isShape(kind)) {
        vec2 a = shapeInk(kind, p, drag.xy, drag.zw, w, int(tool.w), res);
        vec3 tint = tool.w > 1.5 ? mix(ink, paper, 0.72) : ink;
        col = mix(col, tint, a.y);
        col = mix(col, ink, a.x);
    }

    // The toolbar: an island with a soft shadow.
    float r = buttonRadius(res);
    float lw = max(r * 0.085, 1.1);
    vec3 island = mix(vec3(1.0), vec3(0.137, 0.137, 0.161), dark);
    vec3 line = mix(vec3(0.11, 0.11, 0.12), vec3(0.88, 0.88, 0.9), dark);
    vec3 chosenColor = mix(vec3(0.878, 0.875, 1.0), vec3(0.25, 0.24, 0.42), dark);
    vec3 hoverColor = mix(vec3(0.94, 0.94, 0.96), vec3(0.2, 0.2, 0.24), dark);
    float bar = toolbar(p, res);
    col *= 1.0 - 0.14 * exp(-max(toolbar(p + vec2(0.0, r * 0.25), res), 0.0) / (r * 0.5));
    col = mix(col, island, fill(bar));
    col = mix(col, mix(vec3(0.88), vec3(0.25), dark), fill(abs(bar) - 0.5) * 0.6);

    int hover = iPointer.z > 0.5 ? buttonAt(iPointer.xy, res) : -1;
    for (int i = 0; i < BUTTONS; i++) {
        vec2 d = p - buttonCenter(i, res);
        if (max(abs(d.x), abs(d.y)) > r * 1.3) {
            continue;
        }
        bool chosen = (i < TOOLS && i == kind)
                   || (i >= FIRST_COLOR && i < FIRST_WIDTH && i - FIRST_COLOR == int(tool.y))
                   || (i >= FIRST_WIDTH && i < FILL && i - FIRST_WIDTH == int(tool.z));
        float back = roundedBox(d, vec2(r * 1.05), r * 0.3);
        if (chosen) {
            col = mix(col, chosenColor, fill(back));
        } else if (i == hover) {
            col = mix(col, hoverColor, fill(back));
        }
        if (i >= FIRST_COLOR && i < FIRST_WIDTH) {
            float swatch = roundedBox(d, vec2(r * 0.55), r * 0.18);
            col = mix(col, inkColor(i - FIRST_COLOR, dark), fill(swatch));
        } else if (i >= FIRST_WIDTH && i < FILL) {
            float t = (i == FIRST_WIDTH ? 0.7 : (i == FIRST_WIDTH + 1 ? 1.6 : 2.8)) * lw;
            col = mix(col, line, fill(segment(d, vec2(-0.55 * r, 0.0), vec2(0.55 * r, 0.0)) - t));
        } else {
            col = mix(col, line, fill(icon(i, d, r, lw, int(tool.w))));
        }
    }

    // The pointer: a dot for the pen, a ring for the eraser, and a cross for
    // the shapes, while it is over the page.
    if (iPointer.z > 0.5 && toolbar(iPointer.xy, res) > 0.0) {
        vec2 d = p - iPointer.xy;
        if (kind == PEN) {
            col = mix(col, ink, fill(length(d) - max(w * 0.5, 1.5)) * 0.9);
        } else if (kind == ERASER) {
            float er = w * 3.0 + 6.0 * scale;
            col = mix(col, line, fill(abs(length(d) - er) - 0.6) * 0.7);
        } else {
            float arm = 7.0 * scale;
            float cross_ = min(max(abs(d.x) - 0.6, abs(d.y) - arm), max(abs(d.y) - 0.6, abs(d.x) - arm));
            col = mix(col, line, fill(cross_) * 0.8);
        }
    }

    col += (hash(p + fract(iTime)) - 0.5) / 255.0;
    fragColor = vec4(col, 1.0);
}
