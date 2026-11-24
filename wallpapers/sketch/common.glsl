// Sketch: the tools, the toolbar, and the shapes, in a hand-drawn style.
//
// The state buffer has four texels (see state.glsl):
//   0: the tool, the color, the stroke width, and the fill (0 none, 1
//      hachure, 2 solid).
//   1: where the drag started, and where it is now, in pixels of the image.
//      With Shift held, the end is already squared or straightened.
//   2: x = 1 while a drag draws, y = 1 on the frame that adds a shape to the
//      page, z = 1 on the frame that clears it, w = 1 on the frame that undoes.
//   3: x = 1 when the pen or the eraser draws in this frame, y = 1 when the
//      page is saved for undo in this frame, zw = the last point of the pen.

const int PEN = 0;
const int LINE = 1;
const int ARROW = 2;
const int RECTANGLE = 3;
const int DIAMOND = 4;
const int ELLIPSE = 5;
const int ERASER = 6;
const int TOOLS = 7;
const int COLORS = 6;
const int WIDTHS = 3;

// The buttons of the toolbar, from the left: the tools, the colors, the
// widths, the fill, undo, and clear.
const int FIRST_COLOR = TOOLS;
const int FIRST_WIDTH = FIRST_COLOR + COLORS;
const int FILL = FIRST_WIDTH + WIDTHS;
const int UNDO = FILL + 1;
const int CLEAR = UNDO + 1;
const int BUTTONS = CLEAR + 1;

vec4 state(sampler2D s, int i) {
    return texelFetch(s, ivec2(i, 0), 0);
}

bool isShape(int tool) {
    return tool >= LINE && tool <= ELLIPSE;
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// ---- colors and sizes ---------------------------------------------------------

// The stroke colors of Excalidraw. The first is black, or white on the dark
// page.
vec3 inkColor(int i, float dark) {
    if (i == 0) return mix(vec3(0.118), vec3(0.91, 0.92, 0.93), dark);
    if (i == 1) return vec3(0.88, 0.19, 0.19);
    if (i == 2) return vec3(0.18, 0.62, 0.27);
    if (i == 3) return mix(vec3(0.1, 0.44, 0.76), vec3(0.35, 0.62, 0.95), dark);
    if (i == 4) return vec3(0.94, 0.55, 0.0);
    return vec3(0.61, 0.21, 0.71);
}

vec3 paperColor(float dark) {
    return mix(vec3(1.0), vec3(0.071), dark);
}

// How big things are on this screen, against a 1080 pixel tall one.
float scaleOf(vec2 res) {
    return max(res.y / 1080.0, 0.6);
}

float strokeWidth(int w, vec2 res) {
    return (w == 0 ? 2.0 : (w == 1 ? 4.0 : 7.5)) * scaleOf(res);
}

// ---- the toolbar ----------------------------------------------------------------
// A row at the top middle, as in Excalidraw, below the bars of most desktops.

float buttonRadius(vec2 res) {
    return max(res.y * 0.017, 9.0);
}

vec2 buttonCenter(int i, vec2 res) {
    float r = buttonRadius(res);
    float slot = float(i) + (i >= FIRST_COLOR ? 0.6 : 0.0) + (i >= FIRST_WIDTH ? 0.6 : 0.0) + (i >= FILL ? 0.6 : 0.0);
    float total = float(BUTTONS - 1) + 1.8;
    return vec2(res.x * 0.5 + (slot - total * 0.5) * r * 2.5, res.y - r * 3.2);
}

int buttonAt(vec2 p, vec2 res) {
    float r = buttonRadius(res);
    for (int i = 0; i < BUTTONS; i++) {
        vec2 d = abs(p - buttonCenter(i, res));
        if (max(d.x, d.y) < r * 1.2) {
            return i;
        }
    }
    return -1;
}

// The distance to the island behind the buttons.
float toolbar(vec2 p, vec2 res) {
    float r = buttonRadius(res);
    vec2 a = buttonCenter(0, res);
    vec2 b = buttonCenter(BUTTONS - 1, res);
    vec2 c = 0.5 * (a + b);
    vec2 half_ = vec2(0.5 * (b.x - a.x) + r * 1.8, r * 1.8);
    vec2 d = abs(p - c) - half_ + r * 0.8;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r * 0.8;
}

// ---- shapes ---------------------------------------------------------------------

float segment(vec2 p, vec2 a, vec2 b) {
    vec2 ab = b - a;
    return length(p - a - ab * clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0));
}

float roundedBox(vec2 p, vec2 h, float r) {
    vec2 d = abs(p) - h + r;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

float rhombus(vec2 p, vec2 b) {
    p = abs(p);
    b = max(b, vec2(1.0));
    float h = clamp(((b.x - 2.0 * p.x) * b.x - (b.y - 2.0 * p.y) * b.y) / dot(b, b), -1.0, 1.0);
    float d = length(p - 0.5 * b * vec2(1.0 - h, 1.0 + h));
    return d * sign(p.x * b.y + p.y * b.x - b.x * b.y);
}

float ellipse(vec2 p, vec2 r) {
    r = max(r, vec2(1.0));
    float k0 = length(p / r);
    float k1 = length(p / (r * r));
    return k0 * (k0 - 1.0) / max(k1, 1e-5);
}

// The distance to the outline of a closed shape dragged from `a` to `b`,
// negative inside.
float outline(int tool, vec2 p, vec2 a, vec2 b) {
    vec2 c = 0.5 * (a + b);
    vec2 h = 0.5 * abs(b - a);
    if (tool == RECTANGLE) return roundedBox(p - c, h, min(min(h.x, h.y) * 0.25, 16.0));
    if (tool == DIAMOND) return rhombus(p - c, h);
    return ellipse(p - c, h);
}

// One hand-drawn line along an outline that is `d` away: drawn twice, each
// time a little off and wobbling slowly, as Excalidraw draws.
float rough(float d, vec2 p, float w, float seed, float scale) {
    vec2 q = p / scale * 0.016;
    float amp = (1.0 + w * 0.12) * scale;
    float first = (noise(q + seed) - 0.5) * 2.0 * amp;
    float second = (noise(q + seed + 31.7) - 0.5) * 2.0 * amp;
    float hw = w * 0.5;
    float a = smoothstep(hw + 0.8, hw - 0.8, abs(d + first));
    float b = smoothstep(hw * 0.75 + 0.8, hw * 0.75 - 0.8, abs(d + second + 0.5 * scale));
    return max(a, b * 0.85);
}

// The ink of a shape at `p`: x = its stroke, y = its fill.
vec2 shapeInk(int tool, vec2 p, vec2 a, vec2 b, float w, int fill, vec2 res) {
    float scale = scaleOf(res);
    float seed = hash(floor(a)) * 100.0;
    if (tool == LINE || tool == ARROW) {
        float d = segment(p, a, b);
        if (tool == ARROW && length(b - a) > 1.0) {
            vec2 dir = normalize(b - a);
            float len = min(max(w * 4.0, 16.0 * scale), length(b - a) * 0.5);
            for (int s = -1; s <= 1; s += 2) {
                float k = float(s) * 0.45;
                vec2 back = vec2(dir.x * cos(k) - dir.y * sin(k), dir.x * sin(k) + dir.y * cos(k));
                d = min(d, segment(p, b, b - back * len));
            }
        }
        return vec2(rough(d, p, w, seed, scale), 0.0);
    }
    float d = outline(tool, p, a, b);
    float stroke = rough(d, p, w, seed, scale);
    float paint = 0.0;
    float inside = smoothstep(1.0, -1.0, d + w * 0.5);
    if (fill == 1) {
        // Hachure: lines at -41 degrees, as Excalidraw draws them.
        vec2 across = vec2(0.656, 0.755);
        float gap = max(w * 3.0, 9.0 * scale);
        float wobble = (noise(p / scale * 0.02 + seed + 7.0) - 0.5) * 2.0 * scale;
        float line = abs(fract((dot(p, across) + wobble) / gap + seed) - 0.5) * gap;
        paint = smoothstep(w * 0.35 + 0.8, w * 0.35 - 0.8, line) * inside;
    } else if (fill == 2) {
        paint = inside;
    }
    return vec2(stroke, paint);
}

// Shift squares a shape, or turns a line to the nearest 15 degrees.
vec2 constrain(int tool, vec2 a, vec2 b) {
    vec2 d = b - a;
    if (tool == LINE || tool == ARROW) {
        float step_ = radians(15.0);
        float angle = floor(atan(d.y, d.x) / step_ + 0.5) * step_;
        return a + vec2(cos(angle), sin(angle)) * length(d);
    }
    float side = max(abs(d.x), abs(d.y));
    return a + vec2(d.x < 0.0 ? -side : side, d.y < 0.0 ? -side : side);
}

vec4 over(vec4 page, vec3 color, float alpha) {
    float a = alpha + page.a * (1.0 - alpha);
    vec3 rgb = a > 0.0 ? (color * alpha + page.rgb * page.a * (1.0 - alpha)) / a : color;
    return vec4(rgb, a);
}
