// A street of Omonia, painted after Yannis Tsarouchis and his Café Neon:
// the fronts of six buildings, straight on, without perspective, their doors
// and windows a grid of rectangles. Each workspace is another front: the
// Café NEON, a pharmacy, a barber, a hotel, a taverna, and a cinema.
//
// By day the openings are dark and the sun throws the shadows of the
// balconies and the awnings across the walls, moving as the sun moves. At
// night the shops light up, the globe lamps glow, and people sit inside.

const int SHOPS = 6;
// Heights, in screen heights from the bottom.
const float STREET = 0.06;
const float CURB = 0.105;
const float GROUND_TOP = 0.56;
const float FLOOR1 = 0.6;
const float FLOOR2 = 0.845;
// How much of the design the screen shows: less than 1 crops in, as the
// painting does, to the shop fronts and the balconies above them.
const float ZOOM = 0.86;

float px;
float W;

// ---- light ------------------------------------------------------------------------

// How much it is night, and how lit the shops are.
float night;
float shopLights;
// The sun on the walls: its color, the light of the shade, how much the
// sun reaches the fronts, and where to look for what casts a shadow.
vec3 sunLight;
vec3 shadeLight;
float sunOnFront;
vec2 toSun;

// ---- shapes ------------------------------------------------------------------------

float sdBox(vec2 p, vec2 b) {
    vec2 d = abs(p) - b;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

// A box from (x0, y0) to (x1, y1). x in fractions of the width of the front.
float rect(vec2 p, float x0, float y0, float x1, float y1) {
    x0 *= W;
    x1 *= W;
    return sdBox(p - vec2(0.5 * (x0 + x1), 0.5 * (y0 + y1)), vec2(0.5 * (x1 - x0), 0.5 * (y1 - y0)));
}

float sdSegment(vec2 p, vec2 a, vec2 b) {
    vec2 ab = b - a;
    return length(p - a - ab * clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0));
}

float fill(float d) {
    return clamp(0.5 - d / px, 0.0, 1.0);
}

// ---- letters -----------------------------------------------------------------------
// Plain, heavy capitals, as the painter lettered NEON. A glyph is 1 tall.

float glyph(vec2 p, int c) {
    float d = 1e3;
    if (c == 0) { // Α
        d = min(sdSegment(p, vec2(-0.3, -0.5), vec2(0.0, 0.5)), sdSegment(p, vec2(0.0, 0.5), vec2(0.3, -0.5)));
        d = min(d, sdSegment(p, vec2(-0.16, -0.14), vec2(0.16, -0.14)));
    } else if (c == 1) { // Β
        d = sdSegment(p, vec2(-0.26, -0.5), vec2(-0.26, 0.5));
        d = min(d, sdSegment(p, vec2(-0.26, 0.5), vec2(0.1, 0.5)));
        d = min(d, sdSegment(p, vec2(0.1, 0.5), vec2(0.23, 0.37)));
        d = min(d, sdSegment(p, vec2(0.23, 0.37), vec2(0.23, 0.13)));
        d = min(d, sdSegment(p, vec2(0.23, 0.13), vec2(0.1, 0.0)));
        d = min(d, sdSegment(p, vec2(-0.26, 0.0), vec2(0.12, 0.0)));
        d = min(d, sdSegment(p, vec2(0.12, 0.0), vec2(0.27, -0.13)));
        d = min(d, sdSegment(p, vec2(0.27, -0.13), vec2(0.27, -0.37)));
        d = min(d, sdSegment(p, vec2(0.27, -0.37), vec2(0.12, -0.5)));
        d = min(d, sdSegment(p, vec2(0.12, -0.5), vec2(-0.26, -0.5)));
    } else if (c == 2) { // Δ
        d = min(sdSegment(p, vec2(-0.3, -0.5), vec2(0.0, 0.5)), sdSegment(p, vec2(0.0, 0.5), vec2(0.3, -0.5)));
        d = min(d, sdSegment(p, vec2(-0.3, -0.5), vec2(0.3, -0.5)));
    } else if (c == 3) { // Ε
        d = sdSegment(p, vec2(-0.24, -0.5), vec2(-0.24, 0.5));
        d = min(d, sdSegment(p, vec2(-0.24, 0.5), vec2(0.24, 0.5)));
        d = min(d, sdSegment(p, vec2(-0.24, 0.0), vec2(0.16, 0.0)));
        d = min(d, sdSegment(p, vec2(-0.24, -0.5), vec2(0.24, -0.5)));
    } else if (c == 4) { // Ι
        d = sdSegment(p, vec2(0.0, -0.5), vec2(0.0, 0.5));
    } else if (c == 5) { // Κ
        d = sdSegment(p, vec2(-0.24, -0.5), vec2(-0.24, 0.5));
        d = min(d, sdSegment(p, vec2(-0.24, -0.04), vec2(0.27, 0.5)));
        d = min(d, sdSegment(p, vec2(-0.07, 0.13), vec2(0.28, -0.5)));
    } else if (c == 6) { // Μ
        d = min(sdSegment(p, vec2(-0.3, -0.5), vec2(-0.3, 0.5)), sdSegment(p, vec2(0.3, -0.5), vec2(0.3, 0.5)));
        d = min(d, min(sdSegment(p, vec2(-0.3, 0.5), vec2(0.0, -0.1)), sdSegment(p, vec2(0.0, -0.1), vec2(0.3, 0.5))));
    } else if (c == 7) { // Ν
        d = min(sdSegment(p, vec2(-0.26, -0.5), vec2(-0.26, 0.5)), sdSegment(p, vec2(0.26, -0.5), vec2(0.26, 0.5)));
        d = min(d, sdSegment(p, vec2(-0.26, 0.5), vec2(0.26, -0.5)));
    } else if (c == 8) { // Ξ
        d = min(sdSegment(p, vec2(-0.26, 0.5), vec2(0.26, 0.5)), sdSegment(p, vec2(-0.26, -0.5), vec2(0.26, -0.5)));
        d = min(d, sdSegment(p, vec2(-0.16, 0.0), vec2(0.16, 0.0)));
    } else if (c == 9) { // Ο
        d = abs(length(p / vec2(0.29, 0.5)) - 1.0) * 0.32;
    } else if (c == 10) { // Ρ
        d = sdSegment(p, vec2(-0.24, -0.5), vec2(-0.24, 0.5));
        d = min(d, sdSegment(p, vec2(-0.24, 0.5), vec2(0.12, 0.5)));
        d = min(d, sdSegment(p, vec2(0.12, 0.5), vec2(0.26, 0.36)));
        d = min(d, sdSegment(p, vec2(0.26, 0.36), vec2(0.26, 0.14)));
        d = min(d, sdSegment(p, vec2(0.26, 0.14), vec2(0.12, 0.0)));
        d = min(d, sdSegment(p, vec2(0.12, 0.0), vec2(-0.24, 0.0)));
    } else if (c == 11) { // Τ
        d = min(sdSegment(p, vec2(-0.3, 0.5), vec2(0.3, 0.5)), sdSegment(p, vec2(0.0, 0.5), vec2(0.0, -0.5)));
    } else if (c == 12) { // Υ
        d = min(sdSegment(p, vec2(-0.3, 0.5), vec2(0.0, 0.0)), sdSegment(p, vec2(0.3, 0.5), vec2(0.0, 0.0)));
        d = min(d, sdSegment(p, vec2(0.0, 0.0), vec2(0.0, -0.5)));
    } else if (c == 13) { // Φ
        d = sdSegment(p, vec2(0.0, -0.5), vec2(0.0, 0.5));
        d = min(d, abs(length(p / vec2(0.32, 0.25)) - 1.0) * 0.27);
    } else { // Χ
        d = min(sdSegment(p, vec2(-0.3, -0.5), vec2(0.3, 0.5)), sdSegment(p, vec2(-0.3, 0.5), vec2(0.3, -0.5)));
    }
    return d;
}

// NEON, ΦΑΡΜΑΚΕΙΟΝ, ΚΟΥΡΕΙΟΝ, ΞΕΝΟΔΟΧΕΙΟΝ, ΤΑΒΕΡΝΑ, ΑΤΤΙΚΟΝ.
const int LETTERS[47] = int[47](7, 3, 9, 7,
                                13, 0, 10, 6, 0, 5, 3, 4, 9, 7,
                                5, 9, 12, 10, 3, 4, 9, 7,
                                8, 3, 7, 9, 2, 9, 14, 3, 4, 9, 7,
                                11, 0, 1, 3, 10, 7, 0,
                                0, 11, 11, 4, 5, 9, 7);
const int WORD_START[6] = int[6](0, 4, 14, 22, 33, 40);
const int WORD_LENGTH[6] = int[6](4, 10, 8, 11, 7, 7);

float advance(int c) {
    return c == 4 ? 0.42 : 0.8;
}

// The sign of a shop, `h` tall, its middle at `at`: the distance to its
// strokes.
float word(vec2 p, int id, vec2 at, float h) {
    vec2 q = (p - at) / h;
    int start = WORD_START[id];
    int count = WORD_LENGTH[id];
    float total = 0.0;
    for (int i = 0; i < 12; i++) {
        if (i < count) total += advance(LETTERS[start + i]);
    }
    if (abs(q.x) > 0.5 * total + 0.3 || abs(q.y) > 0.7) {
        return 1e3;
    }
    float x = -0.5 * total;
    float d = 1e3;
    for (int i = 0; i < 12; i++) {
        if (i >= count) break;
        int c = LETTERS[start + i];
        float a = advance(c);
        d = min(d, glyph(q - vec2(x + 0.5 * a, 0.0), c));
        x += a;
    }
    return (d - 0.1) * h;
}

// ---- what the front is made of ------------------------------------------------------

const int WALL = 0;
const int TRIM = 1;
const int GLASS = 2;
const int DARK = 3;
const int IRON = 4;
const int INK = 5;
const int CANVAS = 6;
const int LAMP = 7;
const int PAINT = 8;

// The paint in this pixel. Each shape covers part of the pixel, and blends
// in by how much, so that edges stay smooth while the street slides past.
// Glass and lamps are lit their own way, so the pixel also keeps how much
// of it they cover, and the pane that the glass belongs to.
vec3 albedo;
float glassCover;
float lampCover;
vec4 pane;
float paneSeed;
// Lights in this pixel at night, added after the shading.
vec3 glow;

void paint(float d, int m, vec3 c) {
    float a = fill(d);
    if (a <= 0.0) {
        return;
    }
    albedo = mix(albedo, c, a);
    glassCover *= 1.0 - a;
    lampCover = m == LAMP ? mix(lampCover, 1.0, a) : lampCover * (1.0 - a);
}

void glass(vec2 p, float x0, float y0, float x1, float y1, float seed) {
    float a = fill(rect(p, x0, y0, x1, y1));
    if (a <= 0.0) {
        return;
    }
    albedo = mix(albedo, vec3(0.1, 0.09, 0.085), a);
    glassCover = mix(glassCover, 1.0, a);
    lampCover *= 1.0 - a;
    pane = vec4(x0 * W, y0, x1 * W, y1);
    paneSeed = seed;
}

// 1 on the first half of each period of `x`, smooth at its edges.
float bands(float x, float period) {
    return fill((abs(fract(x / period + 0.25) - 0.5) - 0.25) * period);
}

// A frame of painted wood around a rectangle, `t` wide.
void frame(vec2 p, float x0, float y0, float x1, float y1, float t, vec3 c) {
    float d = rect(p, x0, y0, x1, y1);
    paint(abs(d) - t, TRIM, c);
}

// A glazed opening: panes in a grid of bars, inside a frame.
void window(vec2 p, float x0, float y0, float x1, float y1, int cols, int rows, vec3 trim, float seed) {
    glass(p, x0, y0, x1, y1, seed);
    vec2 q = vec2((p.x / W - x0) / (x1 - x0), (p.y - y0) / (y1 - y0));
    if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
        vec2 cell = q * vec2(float(cols), float(rows));
        vec2 bar = abs(fract(cell) - 0.5) * vec2((x1 - x0) * W / float(cols), (y1 - y0) / float(rows));
        vec2 half_ = 0.5 * vec2((x1 - x0) * W / float(cols), (y1 - y0) / float(rows));
        float d = min(half_.x - bar.x, half_.y - bar.y) - 0.0022;
        paint(d, TRIM, trim);
    }
    frame(p, x0, y0, x1, y1, 0.004, trim);
}

// ---- the upper floors --------------------------------------------------------------

// French windows with shutters, and wrought-iron balconies, on two floors.
void upperFloors(vec2 p, int kind, vec3 wallColor, vec3 trim, float v) {
    int windows = kind == 3 ? 5 : (kind == 1 || kind == 4 ? 3 : 4);
    float n = float(windows);
    float f = p.x / W;
    float i = clamp(floor(f * n), 0.0, n - 1.0);
    float cx = (i + 0.5) / n;
    vec3 shutter = kind == 2 ? vec3(0.42, 0.5, 0.52) : (kind == 4 ? vec3(0.5, 0.46, 0.34) : vec3(0.36, 0.44, 0.38));
    for (int fl = 0; fl < 2; fl++) {
        float base = fl == 0 ? FLOOR1 : FLOOR2;
        float seed = v * 31.0 + i * 7.0 + float(fl) * 3.0;
        float hw = 0.036;
        float y0 = base + 0.018;
        float y1 = base + 0.19;
        // Shutters, open against the wall, or closed over the window.
        bool closed = hash1(seed) < 0.3;
        float louvers = 0.6 + 0.4 * step(0.5, fract((p.y - y0) / 0.008));
        paint(rect(p, cx - (hw + 0.033) / W, y0, cx - hw / W, y1), PAINT, shutter * louvers);
        paint(rect(p, cx + hw / W, y0, cx + (hw + 0.033) / W, y1), PAINT, shutter * louvers);
        window(p, cx - hw / W, y0, cx + hw / W, y1, 2, 3, trim, seed);
        if (closed) {
            paint(rect(p, cx - hw / W, y0, cx + hw / W, y1), PAINT, shutter * louvers * 0.92);
        }
        // A cloth left out to dry on a railing, as in the painting.
        if (fl == 0 && hash1(seed + 5.0) > 0.86) {
            paint(rect(p, cx - 0.03 / W, base + 0.03, cx + 0.025 / W, base + 0.06) + 0.003 * sin(p.x * 400.0), PAINT, vec3(0.93, 0.92, 0.88));
        }
        // The lintel over the window, and a small pediment on the hotel.
        paint(rect(p, cx - (hw + 0.012) / W, y1 + 0.004, cx + (hw + 0.012) / W, y1 + 0.016), TRIM, trim);
        if (kind == 3) {
            vec2 tp = p - vec2(cx * W, y1 + 0.016);
            float tri = max(dot(vec2(abs(tp.x) - hw - 0.014, tp.y), normalize(vec2(0.02, hw + 0.014))), -tp.y);
            paint(tri, TRIM, trim);
        }
        // The balcony: a stone slab on brackets, and an iron railing of
        // bars and scrolls.
        bool continuous = kind == 0 || kind == 3;
        float bx0 = continuous && fl == 0 ? 0.02 : cx - (hw + 0.05) / W;
        float bx1 = continuous && fl == 0 ? 0.98 : cx + (hw + 0.05) / W;
        paint(rect(p, bx0, base, bx1, base + 0.011), TRIM, trim * 0.95);
        float bracket = rect(p, bx0, base - 0.018, bx1, base);
        float bracketX = fract((p.x / W - bx0) * W / 0.05);
        paint(max(bracket, (abs(bracketX - 0.5) - 0.12 - (base - p.y) * 3.0) * 0.05), TRIM, trim * 0.85);
        float rail = rect(p, bx0, base + 0.011, bx1, base + 0.065);
        if (rail < px) {
            float rx = fract((p.x - bx0 * W) / 0.026) - 0.5;
            float ry = p.y - base - 0.038;
            float bars = abs(rx) - 0.035;
            float scroll = abs(length(vec2(rx * 0.026, ry - 0.008 * sign(rx))) - 0.007) - 0.0011;
            float rails = min(abs(p.y - base - 0.064) - 0.0018, abs(p.y - base - 0.014) - 0.0014);
            paint(max(min(min(bars * 0.026, scroll), rails), rail), IRON, vec3(0.13, 0.13, 0.14));
        }
    }
    // The cornices: under the first floor, and between the floors.
    paint(rect(p, 0.0, GROUND_TOP, 1.0, GROUND_TOP + 0.04) , TRIM, trim * 0.97);
    paint(abs(p.y - GROUND_TOP - 0.014) - 0.002, TRIM, trim * 0.8);
    float dentils = max(rect(p, 0.0, GROUND_TOP + 0.022, 1.0, GROUND_TOP + 0.03), (abs(fract(p.x / 0.014) - 0.5) - 0.25) * 0.014);
    paint(dentils, TRIM, trim * 0.82);
    paint(rect(p, 0.0, FLOOR2 - 0.012, 1.0, FLOOR2 - 0.002), TRIM, trim * 0.95);
}

// ---- the shop fronts ----------------------------------------------------------------

void cafe(vec2 p, vec3 trim, vec3 iron) {
    // A dark arcade at the left, with an iron lattice over its door.
    paint(rect(p, 0.03, CURB, 0.16, 0.47), DARK, vec3(0.08, 0.075, 0.07));
    vec2 lp = vec2(p.x / 0.03, p.y / 0.03);
    float lattice = abs(fract(lp.x + lp.y) - 0.5) * 0.03 - 0.001;
    lattice = min(lattice, abs(fract(lp.x - lp.y) - 0.5) * 0.03 - 0.001);
    paint(max(lattice, rect(p, 0.03, 0.37, 0.16, 0.47)), IRON, vec3(0.55, 0.56, 0.58));
    frame(p, 0.03, CURB, 0.16, 0.47, 0.005, trim);
    paint(rect(p, 0.185, CURB, 0.21, GROUND_TOP), TRIM, trim * 0.9);
    // Three bays between iron columns.
    for (int b = 0; b < 3; b++) {
        float x0 = b == 0 ? 0.23 : (b == 1 ? 0.465 : 0.705);
        float x1 = b == 0 ? 0.455 : (b == 1 ? 0.695 : 0.94);
        float fb = float(b);
        // High up: square windows, dark, and on the right a round one.
        for (int k = 0; k < 3; k++) {
            float c = mix(x0, x1, (float(k) + 0.5) / 3.0);
            if (b == 2 && k == 1) {
                paint(rect(p, c - 0.03 / W, 0.49, c + 0.03 / W, 0.55), TRIM, trim);
                float porthole = length(p - vec2(c * W, 0.52)) - 0.024;
                if (porthole < px) {
                    float before = glassCover;
                    vec3 under = albedo;
                    glass(p, c - 0.024 / W, 0.496, c + 0.024 / W, 0.544, 90.0 + fb);
                    // Only the round part of the square is glass.
                    float a = fill(porthole);
                    glassCover = mix(before, glassCover, a);
                    albedo = mix(under, albedo, a);
                }
                paint(abs(porthole) - 0.0035, IRON, iron);
            } else {
                window(p, c - 0.025 / W, 0.495, c + 0.025 / W, 0.545, 1, 1, trim, 20.0 + fb * 3.0 + float(k));
            }
        }
        // The sign band: NEON in the middle, framed panels at the sides.
        if (b == 1) {
            paint(word(p, 0, vec2(0.58 * W, 0.457), 0.045), INK, vec3(0.13, 0.12, 0.12));
        } else {
            frame(p, x0 + 0.01, 0.43, x1 - 0.01, 0.484, 0.003, trim);
        }
        // Transoms, then the big glass below.
        for (int k = 0; k < 3; k++) {
            float a = mix(x0, x1, float(k) / 3.0);
            float c2 = mix(x0, x1, float(k + 1) / 3.0);
            window(p, a + 0.004, 0.368, c2 - 0.004, 0.418, 1, 1, trim, 40.0 + fb * 3.0 + float(k));
        }
        if (b == 1) {
            window(p, x0 + 0.01, CURB + 0.004, 0.575, 0.355, 1, 1, trim, 60.0);
            window(p, 0.588, CURB + 0.004, x1 - 0.012, 0.355, 1, 3, trim, 61.0);
            paint(rect(p, 0.588, CURB + 0.004, x1 - 0.012, 0.16), TRIM, trim);
        } else {
            window(p, x0 + 0.01, CURB + 0.004, x1 - 0.01, 0.355, 2, 1, trim, 62.0 + fb);
        }
    }
    // The iron columns of the front.
    for (int c = 0; c < 4; c++) {
        float x = c == 0 ? 0.226 : (c == 1 ? 0.46 : (c == 2 ? 0.7 : 0.944));
        paint(rect(p, x - 0.004 / W, CURB, x + 0.004 / W, GROUND_TOP), IRON, iron);
    }
}

void pharmacy(vec2 p, vec3 trim) {
    paint(rect(p, 0.02, CURB, 0.06, GROUND_TOP), TRIM, trim * 0.92);
    paint(rect(p, 0.94, CURB, 0.98, GROUND_TOP), TRIM, trim * 0.92);
    // A dark green signboard with cream letters.
    paint(rect(p, 0.1, 0.465, 0.9, 0.535), PAINT, vec3(0.16, 0.28, 0.23));
    frame(p, 0.1, 0.465, 0.9, 0.535, 0.004, vec3(0.75, 0.66, 0.42));
    paint(word(p, 1, vec2(0.5 * W, 0.5), 0.038), PAINT, vec3(0.9, 0.85, 0.7));
    // Two windows of shelves, and the door between them.
    for (int s = 0; s < 2; s++) {
        float x0 = s == 0 ? 0.1 : 0.62;
        float x1 = s == 0 ? 0.38 : 0.9;
        paint(rect(p, x0, CURB, x1, 0.17), TRIM, trim * 0.9);
        frame(p, x0 + 0.02, CURB + 0.012, x1 - 0.02, 0.158, 0.003, trim * 0.75);
        window(p, x0, 0.175, x1, 0.44, 2, 1, trim, 70.0 + float(s));
        for (int k = 0; k < 2; k++) {
            float sy = 0.27 + float(k) * 0.08;
            paint(rect(p, x0 + 0.005, sy, x1 - 0.005, sy + 0.006), TRIM, trim * 0.85);
            // Bottles on the shelves.
            float bx = fract((p.x / W - x0) * W / 0.022 + float(k) * 0.37);
            float bottle = max(rect(p, x0 + 0.01, sy + 0.006, x1 - 0.01, sy + 0.03 + 0.012 * hash1(floor((p.x / W - x0) * W / 0.022) + float(k))), abs(bx - 0.5) * 0.022 - 0.006);
            vec3 tint = hash1(floor((p.x / W) * W / 0.022) * 3.0 + float(k)) > 0.5 ? vec3(0.45, 0.2, 0.15) : vec3(0.2, 0.3, 0.42);
            paint(bottle, PAINT, tint);
        }
    }
    window(p, 0.43, CURB + 0.004, 0.57, 0.44, 1, 3, trim, 72.0);
    paint(rect(p, 0.43, CURB + 0.004, 0.57, 0.17), TRIM, trim);
}

void barber(vec2 p, vec3 trim, float v) {
    paint(rect(p, 0.2, 0.47, 0.8, 0.53), TRIM, trim);
    paint(word(p, 2, vec2(0.5 * W, 0.5), 0.04), INK, vec3(0.14, 0.13, 0.13));
    window(p, 0.1, 0.27, 0.26, 0.44, 1, 2, trim, 80.0);
    paint(rect(p, 0.1, CURB, 0.26, 0.27), TRIM, trim * 0.9);
    frame(p, 0.115, CURB + 0.012, 0.245, 0.255, 0.003, trim * 0.72);
    window(p, 0.32, 0.2, 0.84, 0.44, 4, 1, trim, 81.0);
    paint(rect(p, 0.32, CURB, 0.84, 0.2), TRIM, trim * 0.9);
    // The pole, turning.
    vec2 pole = p - vec2(0.9 * W, 0.34);
    float poleD = sdBox(pole, vec2(0.012, 0.075));
    if (poleD < px) {
        float a = asin(clamp(pole.x / 0.012, -1.0, 1.0));
        float spiral = pole.y * 18.0 + a * 0.32 - iTime * 0.25;
        float red = bands(spiral, 1.0);
        float blue = bands(spiral + 0.5, 1.0) * bands(spiral * 2.0 + 0.5, 1.0);
        vec3 stripe = mix(mix(vec3(0.93, 0.92, 0.88), vec3(0.78, 0.15, 0.13), red * bands(spiral * 2.0, 1.0)), vec3(0.18, 0.3, 0.6), blue);
        paint(poleD, PAINT, stripe * (0.78 + 0.22 * cos(a)));
    }
    paint(rect(p, 0.9 - 0.016 / W, 0.26, 0.9 + 0.016 / W, 0.268), TRIM, trim * 0.8);
    paint(rect(p, 0.9 - 0.016 / W, 0.412, 0.9 + 0.016 / W, 0.42), TRIM, trim * 0.8);
}

void hotel(vec2 p, vec3 trim, vec3 iron) {
    paint(word(p, 3, vec2(0.5 * W, 0.577), 0.024), INK, vec3(0.15, 0.14, 0.13));
    // Pilasters with capitals either side of the door.
    for (int s = 0; s < 2; s++) {
        float x0 = s == 0 ? 0.37 : 0.6;
        paint(rect(p, x0, CURB, x0 + 0.03, 0.5), TRIM, trim * 0.95);
        paint(rect(p, x0 - 0.004, 0.5, x0 + 0.034, 0.515), TRIM, trim);
    }
    // The door, under a fanlight.
    float c = 0.5 * W;
    float r = 0.1 * W;
    vec2 fp = p - vec2(c, 0.42);
    float fan = max(length(fp) - r, -fp.y);
    if (fan < px) {
        float before = glassCover;
        glass(p, 0.4, 0.42, 0.6, 0.42 + r, 95.0);
        glassCover = mix(before, glassCover, fill(fan));
        float spokes = abs(fract(atan(fp.y, fp.x) / 3.14159 * 6.0) - 0.5) * length(fp) * 0.5 - 0.0018;
        paint(min(spokes, abs(length(fp) - r * 0.35) - 0.002), TRIM, trim);
    }
    paint(abs(fan) - 0.004, TRIM, trim);
    window(p, 0.4, CURB + 0.004, 0.6, 0.42, 2, 3, trim, 96.0);
    paint(rect(p, 0.4, CURB + 0.004, 0.6, 0.17), DARK, vec3(0.28, 0.17, 0.1));
    // Windows behind iron grilles.
    for (int s = 0; s < 2; s++) {
        float x0 = s == 0 ? 0.12 : 0.71;
        window(p, x0, 0.22, x0 + 0.17, 0.44, 2, 2, trim, 97.0 + float(s));
        float bars = abs(fract((p.x / W - x0) * W / 0.018) - 0.5) * 0.018 - 0.0012;
        paint(max(bars, rect(p, x0, 0.22, x0 + 0.17, 0.44)), IRON, iron * 0.5);
        paint(rect(p, x0 - 0.01, 0.205, x0 + 0.18, 0.22), TRIM, trim);
    }
    // Two lanterns.
    for (int s = 0; s < 2; s++) {
        float x = s == 0 ? 0.34 : 0.66;
        vec2 lp = p - vec2(x * W, 0.42);
        paint(sdBox(lp, vec2(0.011, 0.02)), LAMP, vec3(0.92, 0.88, 0.75));
        paint(sdBox(lp - vec2(0.0, 0.024), vec2(0.014, 0.004)), IRON, iron);
        glow += vec3(1.0, 0.82, 0.55) * shopLights * 0.25 * exp(-length(lp) * 30.0);
    }
}

void taverna(vec2 p, vec3 trim) {
    paint(word(p, 4, vec2(0.5 * W, 0.47), 0.042), PAINT, vec3(0.55, 0.2, 0.15));
    paint(rect(p, 0.4, CURB, 0.54, 0.43), PAINT, vec3(0.3, 0.2, 0.13));
    window(p, 0.415, 0.28, 0.525, 0.415, 1, 2, trim * 0.85, 100.0);
    frame(p, 0.4, CURB, 0.54, 0.43, 0.004, trim);
    for (int s = 0; s < 2; s++) {
        float x0 = s == 0 ? 0.1 : 0.62;
        float x1 = s == 0 ? 0.34 : 0.88;
        window(p, x0, 0.2, x1, 0.43, 2, 1, trim, 101.0 + float(s));
        paint(rect(p, x0, CURB, x1, 0.2), TRIM, trim * 0.9);
        // Red and white checked curtains on the lower half.
        float curtain = rect(p, x0 + 0.006, 0.205, x1 - 0.006, 0.3);
        if (curtain < px) {
            float a = bands(p.x, 0.024);
            float b = bands(p.y, 0.024);
            vec3 check = mix(vec3(0.92, 0.9, 0.85), vec3(0.75, 0.2, 0.16), a * (1.0 - b) + b * (1.0 - a));
            paint(curtain, PAINT, check);
        }
    }
}

void cinema(vec2 p, vec3 trim, vec3 iron) {
    // The marquee, its border of bulbs, and the name.
    paint(rect(p, 0.15, 0.465, 0.85, 0.54), TRIM, vec3(0.88, 0.86, 0.8));
    paint(word(p, 5, vec2(0.5 * W, 0.502), 0.042), INK, vec3(0.62, 0.15, 0.12));
    float edge = abs(rect(p, 0.155, 0.47, 0.845, 0.535)) - 0.0;
    vec2 bulbAt = vec2(fract(p.x / 0.022) - 0.5, 0.0);
    float alongTop = min(abs(p.y - 0.47), abs(p.y - 0.535));
    if (rect(p, 0.15, 0.462, 0.85, 0.543) < 0.0 && alongTop < 0.008) {
        float bulb = length(vec2(bulbAt.x * 0.022, alongTop)) - 0.004;
        float chase = step(0.5, fract(floor(p.x / 0.022) / 3.0 - iTime * 0.8));
        paint(bulb, LAMP, vec3(0.95, 0.9, 0.75));
        glow += vec3(1.0, 0.85, 0.5) * shopLights * (0.4 + 0.6 * chase) * smoothstep(0.006, 0.0, bulb + 0.004) * 1.2;
    }
    // Posters at each side, in strong colors.
    for (int s = 0; s < 2; s++) {
        float x0 = s == 0 ? 0.04 : 0.86;
        float x1 = x0 + 0.1;
        frame(p, x0, 0.17, x1, 0.43, 0.005, vec3(0.6, 0.5, 0.3));
        float poster = rect(p, x0, 0.17, x1, 0.43);
        if (poster < px) {
            vec2 mid = vec2((x0 + 0.05) * W, 0.0);
            vec3 c = s == 0 ? vec3(0.82, 0.68, 0.3) : vec3(0.2, 0.32, 0.62);
            c = mix(c, s == 0 ? vec3(0.72, 0.18, 0.14) : vec3(0.88, 0.8, 0.6), fill(length(p - mid - vec2(0.0, 0.33)) - 0.036));
            c = mix(c, vec3(0.12), fill(sdBox(p - mid - vec2(0.0, 0.218), vec2(0.05, 0.01))));
            paint(poster, PAINT, c);
        }
    }
    // Three glazed doors, and the ticket window.
    for (int k = 0; k < 3; k++) {
        float x0 = 0.32 + float(k) * 0.125;
        window(p, x0, CURB + 0.004, x0 + 0.11, 0.43, 1, 2, trim, 110.0 + float(k));
        paint(rect(p, x0 + 0.01, 0.25, x0 + 0.1, 0.256), IRON, vec3(0.7, 0.58, 0.3));
    }
    window(p, 0.19, 0.24, 0.27, 0.38, 1, 1, trim, 115.0);
}

// ---- night behind the glass -----------------------------------------------------------

// What shows through a pane at night: warm light, brighter at the top,
// panels of orange on the far wall, a lamp, and people sitting.
vec3 interior(vec2 p, int kind) {
    vec2 q = (p - pane.xy) / max(pane.zw - pane.xy, vec2(1e-3));
    float s = paneSeed;
    vec3 light = mix(vec3(0.97, 0.82, 0.52), vec3(1.0, 0.93, 0.74), q.y);
    if (hash1(s * 1.7) > 0.55) {
        light = mix(light, vec3(0.9, 0.52, 0.28), step(q.y, 0.42 + 0.1 * hash1(s)));
    }
    if (hash1(s * 2.3) > 0.75) {
        light = mix(light, vec3(0.96, 0.94, 0.86), 0.6);
    }
    // A lamp on the ceiling, when the pane reaches it.
    float h = pane.w - pane.y;
    if (h > 0.1) {
        vec2 lamp = vec2(mix(pane.x, pane.z, 0.5 + 0.3 * (hash1(s * 3.1) - 0.5)), pane.w - 0.03);
        light += vec3(1.0, 0.95, 0.8) * exp(-length(p - lamp) * 90.0) * 0.6;
    }
    // People at the tables, dark against the light, in the café and the
    // taverna, now and then elsewhere.
    float people = kind == 0 || kind == 4 ? 0.85 : 0.3;
    if (pane.y < 0.2 && h > 0.1) {
        for (int i = 0; i < 3; i++) {
            float fi = float(i);
            if (hash1(s * 5.0 + fi) > people) {
                continue;
            }
            float x = mix(pane.x, pane.z, 0.2 + 0.3 * fi + 0.1 * (hash1(s + fi) - 0.5));
            vec2 head = p - vec2(x, pane.y + 0.095 + 0.01 * hash1(s * 2.0 + fi));
            float body = sdBox(p - vec2(x, pane.y + 0.05), vec2(0.016, 0.04)) - 0.006;
            float d = min(length(head) - 0.011, body);
            light = mix(light, vec3(0.16, 0.13, 0.12), fill(d));
        }
        // The edge of the tables.
        light = mix(light, vec3(0.3, 0.22, 0.16), fill(abs(p.y - pane.y - 0.06) - 0.003) * 0.8);
    }
    return light;
}

// ---- in front: chairs, tables, the kiosk, a sailor ------------------------------------

float chair(vec2 p) {
    float t = 0.0016;
    float d = sdSegment(p, vec2(-0.012, 0.0), vec2(-0.01, 0.045)) - t;
    d = min(d, sdSegment(p, vec2(0.012, 0.0), vec2(0.01, 0.045)) - t);
    d = min(d, abs(length((p - vec2(0.0, 0.045)) / vec2(1.0, 0.25)) - 0.013) * 0.4 - t);
    d = min(d, sdSegment(p, vec2(-0.01, 0.045), vec2(-0.012, 0.095)) - t);
    d = min(d, sdSegment(p, vec2(0.01, 0.045), vec2(0.012, 0.095)) - t);
    d = min(d, abs(length((p - vec2(0.0, 0.088)) / vec2(1.0, 0.7)) - 0.012) - t);
    return d;
}

float table(vec2 p) {
    float t = 0.0018;
    float d = sdBox(p - vec2(0.0, 0.064), vec2(0.024, 0.0025));
    d = min(d, sdSegment(p, vec2(0.0, 0.004), vec2(0.0, 0.062)) - t);
    d = min(d, sdSegment(p, vec2(-0.012, 0.0), vec2(0.012, 0.0)) - t);
    return d;
}

float kiosk(vec2 p, out vec3 c) {
    // The kiosk of the painting: a tall box of white panels, with blue
    // edges and bands, and a lid.
    float body = sdBox(p - vec2(0.0, 0.13), vec2(0.058, 0.13));
    float lid = sdBox(p - vec2(0.0, 0.268), vec2(0.064, 0.009));
    c = vec3(0.84, 0.84, 0.8) * (0.95 + 0.05 * step(0.92, fract(p.y / 0.045)));
    float blue = min(abs(abs(p.x) - 0.054) - 0.0045, min(abs(p.y - 0.02) - 0.009, abs(p.y - 0.245) - 0.011));
    c = mix(c, vec3(0.18, 0.3, 0.6), fill(blue));
    c = mix(c, vec3(0.32, 0.4, 0.62), fill(lid));
    return min(body, lid);
}

float sailor(vec2 p, out vec3 c) {
    c = vec3(0.1, 0.11, 0.16);
    float d = sdBox(p - vec2(0.0, 0.07), vec2(0.009, 0.07)) - 0.002;
    d = min(d, sdBox(p - vec2(0.0, 0.165), vec2(0.016, 0.03)) - 0.004);
    float head = length(p - vec2(0.0, 0.212)) - 0.01;
    float cap = sdBox(p - vec2(0.0, 0.226), vec2(0.012, 0.004));
    c = mix(c, vec3(0.55, 0.42, 0.34), fill(head));
    c = mix(c, vec3(0.92, 0.92, 0.9), fill(cap));
    return min(min(d, head), cap);
}

// ---- shadows ---------------------------------------------------------------------------

// The distance to a convex polygon of six corners, given counterclockwise.
float sdHexagon(vec2 p, vec2 a, vec2 b, vec2 c, vec2 d, vec2 e, vec2 f) {
    // Filled a corner at a time: Mali's compiler refuses the constructor
    // vec2[6](...) with "no default precision defined for variable".
    highp vec2 v[6];
    v[0] = a;
    v[1] = b;
    v[2] = c;
    v[3] = d;
    v[4] = e;
    v[5] = f;
    float dist = dot(p - v[0], p - v[0]);
    float inside = 1.0;
    for (int i = 0; i < 6; i++) {
        int j = i == 0 ? 5 : i - 1;
        vec2 edge = v[j] - v[i];
        vec2 w = p - v[i];
        vec2 bb = w - edge * clamp(dot(w, edge) / max(dot(edge, edge), 1e-9), 0.0, 1.0);
        dist = min(dist, dot(bb, bb));
        bool c1 = p.y >= v[i].y;
        bool c2 = p.y < v[j].y;
        bool c3 = edge.x * w.y > edge.y * w.x;
        if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) {
            inside = -inside;
        }
    }
    return inside * sqrt(dist);
}

// The distance to the shadow of a box from (x0, y0) to (x1, y1), in world
// units, that stands `depth` out from the wall: the box swept away from the
// sun, from the wall to where its edge projects. Mirrored so that the sweep
// always goes down and to the left, where the hexagon has a fixed shape.
float sweptBox(vec2 p, float x0, float y0, float x1, float y1, float depth) {
    vec2 w = -toSun * depth;
    if (w.x > 0.0) {
        p.x = -p.x;
        float t = x0;
        x0 = -x1;
        x1 = -t;
        w.x = -w.x;
    }
    w = min(w, vec2(-1e-5));
    return sdHexagon(p, vec2(x0 + w.x, y0 + w.y), vec2(x1 + w.x, y0 + w.y), vec2(x1, y0),
                     vec2(x1, y1), vec2(x0, y1), vec2(x0 + w.x, y1 + w.y));
}

float boxD(vec2 p, float x0, float y0, float x1, float y1) {
    return sdBox(p - vec2(0.5 * (x0 + x1), 0.5 * (y0 + y1)), vec2(0.5 * (x1 - x0), 0.5 * (y1 - y0)));
}

// How much `p` is in shadow: under the balconies, the cornices, the awnings,
// and the marquee. The edge of a shadow softens with how far the light
// travels past what casts it, and an overhang does not shade itself.
float shadowAt(vec2 p, int kind) {
    float balcony = 0.06;
    float awning = 0.1;
    float cornice = 0.022;
    float d = 1e3;
    float self = 1e3;

    // The balcony slabs, laid out as upperFloors lays them out. The shadow
    // of a neighbor's balcony can fall here, so look at three.
    int windows = kind == 3 ? 5 : (kind == 1 || kind == 4 ? 3 : 4);
    float n = float(windows);
    float hw = 0.036;
    float i = clamp(floor((p.x + toSun.x * balcony * 0.5) / W * n), 0.0, n - 1.0);
    for (int fl = 0; fl < 2; fl++) {
        float base = fl == 0 ? FLOOR1 : FLOOR2;
        if ((kind == 0 || kind == 3) && fl == 0) {
            d = min(d, sweptBox(p, 0.02 * W, base, 0.98 * W, base + 0.011, balcony));
            self = min(self, boxD(p, 0.02 * W, base, 0.98 * W, base + 0.011));
        } else {
            for (int k = -1; k <= 1; k++) {
                float j = i + float(k);
                if (j < 0.0 || j > n - 1.0) continue;
                float cx = (j + 0.5) / n * W;
                d = min(d, sweptBox(p, cx - hw - 0.05, base, cx + hw + 0.05, base + 0.011, balcony));
                self = min(self, boxD(p, cx - hw - 0.05, base, cx + hw + 0.05, base + 0.011));
            }
        }
    }
    float soft = px + 0.05 * length(toSun) * balcony;
    float s = clamp(0.5 - d / soft, 0.0, 1.0);

    // The awnings and the marquee.
    float a = 1e3;
    if (kind == 0) a = sweptBox(p, 0.22 * W, 0.53, W, FLOOR1 - 0.004, awning);
    if (kind == 4) a = sweptBox(p, 0.08 * W, 0.53, 0.92 * W, FLOOR1 - 0.004, awning);
    if (kind == 5) a = sweptBox(p, 0.15 * W, 0.465, 0.85 * W, 0.54, awning);
    if (kind == 0) self = min(self, boxD(p, 0.22 * W, 0.53, W, FLOOR1 - 0.004));
    if (kind == 4) self = min(self, boxD(p, 0.08 * W, 0.53, 0.92 * W, FLOOR1 - 0.004));
    if (kind == 5) self = min(self, boxD(p, 0.15 * W, 0.465, 0.85 * W, 0.54));
    s = max(s, clamp(0.5 - a / (px + 0.05 * length(toSun) * awning), 0.0, 1.0));

    // The cornices: under the first floor, and between the floors.
    float c = min(sweptBox(p, -1.0, GROUND_TOP, W + 1.0, GROUND_TOP + 0.04, cornice),
                  sweptBox(p, -1.0, FLOOR2 - 0.012, W + 1.0, FLOOR2 - 0.002, cornice));
    s = max(s, clamp(0.5 - c / (px + 0.05 * length(toSun) * cornice), 0.0, 1.0));

    return s * clamp(0.5 + self / px, 0.0, 1.0);
}

// ---- the picture ---------------------------------------------------------------------

// The picture at `uv`, with the street moved by `shift`.
vec3 scene(vec2 uv, float shift) {
    // The hand of the painter: every edge wavers a little. The wavering
    // belongs to the street and moves with it.
    vec2 base = uv * ZOOM + vec2(shift, 0.0);
    vec2 wobble = 0.0017 * ZOOM * (vec2(noise2(base * 36.0), noise2(base * 36.0 + 7.3)) - 0.5);
    vec2 world = base + wobble;
    float v = floor(world.x / W);
    int kind = int(mod(v, float(SHOPS)));
    vec2 p = vec2(world.x - v * W, world.y);

    // Each front has its own color of plaster.
    vec3 wallColor = kind == 0 ? vec3(0.6, 0.58, 0.52) : (kind == 1 ? vec3(0.66, 0.6, 0.47)
                   : (kind == 2 ? vec3(0.64, 0.55, 0.52) : (kind == 3 ? vec3(0.7, 0.67, 0.6)
                   : (kind == 4 ? vec3(0.55, 0.58, 0.51) : vec3(0.52, 0.5, 0.47)))));
    vec3 trim = mix(wallColor, vec3(0.86, 0.85, 0.8), 0.6);
    vec3 iron = vec3(0.36, 0.42, 0.48);

    albedo = wallColor;
    glassCover = 0.0;
    lampCover = 0.0;
    pane = vec4(0.0);
    paneSeed = 0.0;
    glow = vec3(0.0);

    if (p.y >= CURB) {
        // The seam between two fronts.
        paint(min(p.x, W - p.x) - 0.006, TRIM, trim * 0.85);
        upperFloors(p, kind, wallColor, trim, v);
        if (kind == 0) cafe(p, trim, iron);
        else if (kind == 1) pharmacy(p, trim);
        else if (kind == 2) barber(p, trim, v);
        else if (kind == 3) hotel(p, trim, iron);
        else if (kind == 4) taverna(p, trim);
        else cinema(p, trim, iron);

        // Striped awnings, hanging in swags, over the café and the taverna.
        if (kind == 0 || kind == 4) {
            float x0 = kind == 0 ? 0.22 : 0.08;
            float x1 = kind == 0 ? 1.0 : 0.92;
            float swag = 0.2;
            float sx = (p.x / W - x0) * W / swag;
            float sag = sin(3.14159 * fract(sx));
            float bottom = 0.55 - 0.034 * sag;
            float awningD = max(max(x0 * W - p.x, p.x - x1 * W), max(p.y - FLOOR1 + 0.004, bottom - p.y));
            if (awningD < px) {
                // The stripes follow the drape, gathered where it hangs from
                // its rings.
                float bend = (p.y - bottom) * 0.25 * cos(3.14159 * fract(sx));
                float stripe = smoothstep(0.42, 0.5, abs(fract((p.x + bend) / 0.024) - 0.5) * 2.0 - 0.0);
                float fold = 0.78 + 0.22 * sag * smoothstep(FLOOR1, bottom, p.y) + 0.1 * smoothstep(0.03, 0.0, p.y - bottom);
                vec3 canvas = mix(vec3(0.9, 0.89, 0.85), vec3(0.58, 0.58, 0.6), stripe) * fold;
                paint(awningD, CANVAS, canvas);
            }
        }
        // Globe lamps on long cords, at the café.
        if (kind == 0) {
            for (int l = 0; l < 3; l++) {
                float x = (l == 0 ? 0.095 : (l == 1 ? 0.385 : 0.875)) * W;
                float y = l == 0 ? 0.37 : 0.4;
                vec2 lp = p - vec2(x, y);
                paint(max(abs(lp.x) - 0.0009, -(lp.y)) + step(GROUND_TOP, p.y), IRON, vec3(0.2));
                float globe = length(lp) - 0.021;
                paint(globe, LAMP, vec3(0.93, 0.93, 0.9) * (0.78 + 0.22 * clamp(-lp.x * sign(toSun.x) / 0.021 + 0.5, 0.0, 1.0)));
                glow += vec3(1.0, 0.94, 0.8) * shopLights * (0.9 * smoothstep(0.004, -0.004, globe) + 0.35 * exp(-max(globe, 0.0) * 38.0));
            }
        }
    } else if (p.y >= STREET) {
        // The pavement, in slabs.
        albedo = vec3(0.74, 0.72, 0.66) * (1.0 - 0.06 * fill((abs(fract(p.x / 0.33 + 0.5) - 0.5)) * 0.33 - 0.0035));
        albedo = mix(albedo, vec3(0.6, 0.58, 0.54), smoothstep(STREET + 0.006, STREET, p.y));
    } else {
        albedo = mix(vec3(0.44, 0.43, 0.41), vec3(0.52, 0.51, 0.48), p.y / STREET);
    }

    // Things on the pavement, in front of the fronts.
    vec3 thing;
    if (kind == 0) {
        float k = kiosk(p - vec2(0.31 * W, STREET + 0.008), thing);
        paint(k, PAINT, thing);
        // The kiosk's sign, lit at night.
        glow += vec3(1.0, 0.92, 0.7) * shopLights * 0.6 * smoothstep(0.004, 0.0, sdBox(p - vec2(0.31 * W, STREET + 0.253), vec2(0.05, 0.009)));
    }
    // Chairs and tables: a few by day, more at night, as in the paintings.
    if (kind == 0 || kind == 4) {
        float cx = p.x / 0.07;
        float c = floor(cx);
        float within = kind == 0 ? step(0.42, c * 0.07 / W) * step(c * 0.07 / W, 0.92) : step(0.1, c * 0.07 / W) * step(c * 0.07 / W, 0.88);
        float show = max(step(0.55, hash1(c + v * 13.0)), shopLights * step(0.25, hash1(c * 1.7 + v)));
        if (within * show > 0.5 || (kind == 0 && abs(c * 0.07 - 0.16 * W) < 0.04)) {
            vec2 q = vec2((fract(cx) - 0.5) * 0.07, p.y - STREET - 0.012) / 1.3;
            float d = mod(c, 3.0) == 1.0 ? table(q) : chair(q * vec2(mod(c, 2.0) * 2.0 - 1.0, 1.0));
            paint(d * 1.3, IRON, vec3(0.12, 0.1, 0.09));
        }
    }
    if (kind == 4) {
        // A wine barrel by the door.
        vec2 q = p - vec2(0.36 * W, STREET + 0.045);
        float barrel = (length(q / vec2(0.026, 0.04)) - 1.0) * 0.026;
        vec3 wood = vec3(0.42, 0.27, 0.15) * (0.8 + 0.2 * cos(clamp(q.x / 0.026, -1.0, 1.0) * 1.5));
        wood *= 1.0 - 0.4 * fill(abs(abs(q.y) - 0.02) - 0.003);
        paint(barrel, PAINT, wood);
    }
    if (kind == 0 && night > 0.3) {
        float sd = sailor(p - vec2(0.64 * W, STREET + 0.01), thing);
        paint(sd, PAINT, thing);
    }

    // ---- light the picture
    // Plaster, paint, and iron: lit by the sun where nothing shades them,
    // and by the sky everywhere.
    float shade = 0.0;
    if (sunOnFront > 0.0 && p.y > CURB) {
        shade = shadowAt(p, kind);
    }
    float direct = sunOnFront * (1.0 - shade);
    vec3 col = albedo * mix(shadeLight, sunLight, direct);
    // Darker just under the cornices, where the sky reaches less.
    float under = exp(-max(GROUND_TOP - p.y, 0.0) * 60.0) * smoothstep(GROUND_TOP + px, GROUND_TOP - px, p.y)
                + exp(-max(FLOOR2 - 0.012 - p.y, 0.0) * 60.0) * smoothstep(FLOOR2 - 0.012 + px, FLOOR2 - 0.012 - px, p.y) * step(FLOOR1, p.y);
    col *= 1.0 - 0.18 * under * step(CURB, p.y);
    // The pavement takes a little shadow at the foot of the kiosk and the
    // chairs.
    if (p.y < CURB && p.y > STREET && sunOnFront > 0.0) {
        col *= 1.0 - 0.18 * sunOnFront * smoothstep(0.03, 0.0, abs(p.y - STREET - 0.01) - 0.004);
    }
    if (glassCover > 0.0) {
        // By day the glass is dark, with a soft sheen of the street, stronger
        // toward the top. At night it shows the lit room behind it.
        vec2 pq = clamp((p - pane.xy) / max(pane.zw - pane.xy, vec2(1e-3)), 0.0, 1.0);
        float sheen = 0.035 + 0.05 * pq.y * (0.6 + 0.4 * noise2(p * 18.0));
        vec3 day = vec3(0.1, 0.09, 0.085) + sheen * mix(shadeLight, sunLight, sunOnFront) * (1.0 - night);
        // The frame shades the inside of the glass along its top and side.
        day *= 0.75 + 0.25 * smoothstep(0.0, 0.08, 1.0 - pq.y) * smoothstep(0.0, 0.06, pq.x);
        bool upper = pane.y > FLOOR1;
        float lit = upper ? step(0.62, hash1(paneSeed * 4.1)) : 1.0;
        vec3 glassColor = mix(day * mix(shadeLight, vec3(1.0), 0.6), interior(p, kind), shopLights * lit);
        col = mix(col, glassColor, glassCover);
    }
    col = mix(col, albedo * 1.1, lampCover * shopLights);

    // At night the light of the shops spills onto the walls, the pavement,
    // and the street.
    if (shopLights > 0.0) {
        float spill = exp(-max(p.y - 0.44, 0.0) * 14.0) * smoothstep(CURB - 0.06, 0.3, p.y);
        float pavement = (1.0 - smoothstep(STREET, CURB, p.y)) * 0.0 + smoothstep(0.0, CURB, p.y) * step(p.y, CURB);
        vec3 warm = vec3(1.0, 0.8, 0.5);
        col += albedo * warm * shopLights * (0.35 * spill * step(CURB, p.y) + 0.45 * pavement) * (1.0 - glassCover);
        // Long reflections of the lights on the street.
        if (p.y < STREET) {
            float streak = smoothstep(0.6, 1.0, noise2(vec2(p.x * 40.0, 3.0))) * (kind == 0 || kind == 4 ? 1.0 : 0.6);
            col += warm * shopLights * streak * 0.18 * (p.y / STREET);
        }
    }
    col += glow;

    // ---- the paint
    // Brush strokes, a little color that wanders, and the weave of the
    // canvas, all fixed to the street, so they move with it.
    vec2 q = world;
    // Each patch of strokes runs its own way, as a brush moves.
    float angle = (noise2(q * 9.0) - 0.5) * 2.4 + (p.y < CURB ? 1.57 : 0.0);
    vec2 dir = vec2(cos(angle), sin(angle));
    vec2 along = vec2(dot(q, dir), dot(q, vec2(-dir.y, dir.x)));
    // The finest strokes fade where they would be smaller than a few pixels.
    float fine = clamp((1.0 / 1100.0) / (px * 3.0), 0.0, 1.0);
    float stroke = noise2(vec2(along.x * 45.0, along.y * 520.0)) * 0.65 + (0.5 + (noise2(vec2(along.x * 90.0, along.y * 1100.0)) - 0.5) * fine) * 0.35;
    col *= 0.93 + 0.13 * stroke;
    // The color wanders a little, warmer here and cooler there, and the
    // paint lies thicker in some places than others.
    float wander = noise2(q * 4.0) - 0.5;
    col *= 1.0 + vec3(0.07, 0.03, -0.05) * wander + 0.06 * (noise2(q * 13.0) - 0.5);
    vec2 weave = world / px;
    col += 0.012 * (sin(weave.x * 2.1) * sin(weave.y * 2.1));
    col += 0.02 * (noise2(weave * 0.7) - 0.5);
    // A little less color than a screen would give, as oils on canvas.
    return mix(vec3(dot(col, vec3(0.3, 0.59, 0.11))), col, 0.88);
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec4 cam = texelFetch(iChannel0, ivec2(0), 0);
    float aspect = iResolution.x / iResolution.y;
    vec2 uv = fragCoord / iResolution.y;
    px = ZOOM / iResolution.y;
    W = aspect * ZOOM;
    float shift = (cam.x - 1.0) * W;

    // The light, from the sun. The fronts face south; the sun is on them
    // from mid morning to mid afternoon, low and gold toward evening.
    vec2 s = sun();
    float elevation = s.x;
    float across = s.y - 180.0;
    night = 1.0 - smoothstep(-9.0, -1.0, elevation);
    shopLights = 1.0 - smoothstep(-2.0, 6.0, elevation);
    float low = 1.0 - smoothstep(4.0, 25.0, elevation);
    sunOnFront = smoothstep(0.0, 4.0, elevation) * smoothstep(88.0, 70.0, abs(across));
    sunLight = mix(vec3(1.22, 1.12, 0.94), vec3(1.22, 0.86, 0.55), low);
    shadeLight = mix(vec3(0.55, 0.59, 0.67), vec3(0.47, 0.45, 0.56), low);
    shadeLight = mix(shadeLight, vec3(0.2, 0.23, 0.28), night);
    float tanUp = clamp(tan(radians(max(elevation, 0.5))) / max(cos(radians(across)), 0.2), 0.0, 4.0);
    float tanSide = clamp(tan(radians(-across)), -3.0, 3.0);
    toSun = vec2(tanSide, tanUp);

    // While the street moves fast, blur it along the way it moves, over the
    // time of one frame, with a few looks at it. At rest, one look.
    float travel = abs(cam.y) * W * min(iTimeDelta, 0.05);
    int looks = int(clamp(ceil(travel / (px * 8.0)), 1.0, 6.0));
    vec3 col = vec3(0.0);
    for (int i = 0; i < 6; i++) {
        if (i >= looks) break;
        float t = looks == 1 ? 0.0 : float(i) / float(looks - 1) - 0.5;
        col += scene(uv, shift - cam.y * W * min(iTimeDelta, 0.05) * t);
    }
    col /= float(looks);
    col *= 1.0 - 0.18 * pow(length(fragCoord / iResolution.xy - 0.5) * 1.25, 2.4);
    fragColor = vec4(col, 1.0);
}
