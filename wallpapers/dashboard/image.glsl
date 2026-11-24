// The dashboard: two dials, and the laptop between them on a glossy floor,
// seen through its keyboard. What doesn't change is in the lettering buffer;
// this pass draws the rest, every frame.
// iChannel0 = labels.png, iChannel1 = the lettering (lettering.glsl),
// iChannel2 = the state (state.glsl), iChannel3 = the history (history.glsl).

// ---------------------------------------------------------------- shapes

float sdRoundRect(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// Which way sdRoundRect grows at p.
vec2 roundRectNormal(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + r;
    vec2 n = q.x > 0.0 && q.y > 0.0 ? normalize(q) : q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
    return n * sign(p);
}

float sdSegment(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a;
    vec2 ba = b - a;
    return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

// The coverage of a shape at distance d from its edge, aa the size of a pixel.
float fill(float d, float aa) {
    return clamp(0.5 - d / aa, 0.0, 1.0);
}

float line(float d, float width, float aa) {
    return clamp(0.5 - (abs(d) - 0.5 * width) / aa, 0.0, 1.0) * min(width / aa, 1.0);
}

float hash(vec2 p) {
    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// ---------------------------------------------------------------- readings
// Read once, in mainImage.

float gLoad;
float gCpu;
float gTemp;
float gHasTemp;
float gMemory;
float gHasMemory;
float gCharge;
float gCharging;
float gPlugged;
float gHasBattery;
float gOverload;
float gFan;
float gFloor;
float gPulse;
float gMode;
vec3 gAccent;

// ---------------------------------------------------------------- the dials
// After the clusters of today rather than a clock: no bezel and no face, a
// thin scale floating on the glass, a blade of light along it up to the
// reading, and a short needle across the end of the blade.

void dial(inout vec3 col, vec2 p, vec2 c, float needle, vec3 hue, float strength) {
    vec2 q = p - c;
    float r = length(q);
    if (r > 1.12 * R) {
        return;
    }
    float rr = r / R;
    float v = along(q);
    float onScale = step(-0.0005, v) * step(v, 1.0005);
    float behind = needle - v;
    float aaV = px / max(r * SWEEP, 1e-4);
    float swept = smoothstep(-aaV, aaV, behind) * onScale;
    float off = abs(r - 0.935 * R);

    // The light of the blade on the glass round it, and a fan of light behind
    // the needle.
    float lit = swept * mix(0.3, 1.0, smoothstep(0.0, max(needle, 0.02), v)) * strength;
    col += hue * lit * exp(-off / 0.012) * 0.16;
    col += hue * swept * exp(-max(behind, 0.0) * SWEEP / 0.4) * smoothstep(0.5, 0.9, rr) * step(rr, 0.935) * 0.1 * strength;

    // The scale: a hairline, red at its end, and the blade over it.
    col += vec3(0.5, 0.55, 0.62) * clamp(1.0 - off / px, 0.0, 1.0) * onScale * 0.2;
    float red = step(0.9, v) * onScale;
    col += vec3(1.0, 0.1, 0.16) * clamp(0.5 - (off - 0.0016) / px, 0.0, 1.0) * red * 0.45;
    col += mix(hue, vec3(1.0), 0.15) * clamp(0.5 - (off - 0.0042) / px, 0.0, 1.0) * lit;

    // The ticks, every 5 %, longer every 10 %, lit up to the needle.
    if (rr > 0.78 && rr < 0.88) {
        float k = floor(clamp(v, 0.0, 1.0) * 20.0 + 0.5);
        vec2 d = toward(k / 20.0);
        bool major = mod(k, 2.0) < 0.5;
        float out_ = dot(q, d);
        float across = abs(d.x * q.y - d.y * q.x);
        float tick = max(across - (major ? 0.0011 : 0.0007), max(R * (major ? 0.8 : 0.83) - out_, out_ - 0.865 * R));
        float a = clamp(0.5 - tick / px, 0.0, 1.0) * step(-0.01, v) * step(v, 1.01);
        float on = smoothstep(k / 20.0 - 0.012, k / 20.0, needle) * strength;
        vec3 unlit = k >= 18.0 ? vec3(0.62, 0.14, 0.18) : vec3(0.33, 0.36, 0.41);
        col = mix(col, mix(unlit, hue * 1.1 + 0.08, on), a);
    }

    // A faint circle round it all.
    col += vec3(0.5, 0.55, 0.62) * clamp(1.0 - abs(r - 1.08 * R) / px, 0.0, 1.0) * 0.06;

    // The needle: a short blade across the scale, clear of the middle.
    vec2 nd = toward(needle);
    float a = dot(q, nd);
    float b = abs(nd.x * q.y - nd.y * q.x);
    float blade = max(b - 0.0014, max(0.77 * R - a, a - 1.03 * R));
    col += hue * exp(-max(blade, 0.0) / 0.0055) * 0.45 * strength;
    col = mix(col, mix(hue, vec3(1.0), 0.75), clamp(0.5 - blade / px, 0.0, 1.0));
}

// A small gauge in the gap at the bottom of a dial: a short arc from left to
// right, filled to `value`.
void gapGauge(inout vec3 col, vec2 p, vec2 c, float value, vec3 hue, float present, float pulse) {
    vec2 q = p - c;
    if (q.y > -0.55 * R || abs(q.x) > 0.7 * R) {
        return;
    }
    const float FROM = -2.15;
    const float TO = -0.99;
    float u = (atan(q.y, q.x) - FROM) / (TO - FROM);
    float on = step(0.0, u) * step(u, 1.0);
    float off = abs(length(q) - 0.935 * R);
    col += vec3(0.5, 0.55, 0.62) * clamp(1.0 - off / px, 0.0, 1.0) * on * 0.2;
    float filled = smoothstep(value + 0.006, value - 0.006, u) * on * present;
    float flash = 1.0 + 1.2 * pulse * exp(-pow((u - mix(-0.15, value, gPulse)) / 0.08, 2.0));
    col += hue * clamp(0.5 - (off - 0.0028) / px, 0.0, 1.0) * filled * 0.9 * flash;
    col += hue * exp(-off / 0.008) * filled * 0.1;
    // A tick at each end.
    for (int i = 0; i < 2; i++) {
        float ang = i == 0 ? FROM : TO;
        vec2 d = vec2(cos(ang), sin(ang));
        float t = max(abs(d.x * q.y - d.y * q.x) - 0.0008, abs(dot(q, d) - 0.935 * R) - 0.012);
        col = mix(col, vec3(0.42, 0.46, 0.52), clamp(0.5 - t / px, 0.0, 1.0));
    }
}

// A reading in the middle of a dial: the number, and % after it.
void readout(inout vec3 col, vec2 p, vec2 c, int value, bool present, vec3 color, float glow) {
    if (abs(p.x - c.x) > 0.11 || abs(p.y - c.y + 0.008) > 0.04) {
        return;
    }
    int g[8] = int[8](0, 0, 0, 0, 0, 0, 0, 0);
    int n = 2;
    if (present) {
        n = digits(g, 0, value, 1);
    } else {
        g[0] = MINUS;
        g[1] = MINUS;
    }
    const float CAP = 0.052;
    float w = textWidth(g, n, CAP);
    vec2 at = c + vec2(-0.009, -0.028);
    ink(col, text(p, g, n, at, CAP, 0.5, 0.0, false), color, 1.0, glow);
    if (present) {
        g[0] = PERCENT;
        ink(col, text(p, g, 1, at + vec2(0.5 * w + 0.004, 0.0), 0.017, 0.0, 0.0, true), vec3(0.5, 0.54, 0.6), 1.0, 0.0);
    }
}

// Whether p is near the reading of the small gauge of the dial at c.
bool nearGap(vec2 p, vec2 c) {
    vec2 d = p - c - vec2(0.008, -0.147);
    return abs(d.x) < 0.07 && abs(d.y) < 0.024;
}

// The reading of a small gauge: its icon, then the number.
void gapReading(inout vec3 col, vec2 p, vec2 c, int g[8], int n, int which, vec3 color, vec3 iconColor) {
    vec2 at = c + vec2(0.008, -0.152);
    float cap = atLeast(0.0112, 5.5);
    ink(col, text(p, g, n, at, cap, 0.5, 0.5, true), color, 1.0, 0.0);
    ink(col, icon(p, which, at + vec2(-0.5 * textWidth(g, n, cap) - cap, 0.5 * cap), 1.3 * cap, 4.0), iconColor, 1.0, 0.0);
}

// ---------------------------------------------------------------- the laptop
// In its own units: the base is 1 wide and 0.68 deep, the front toward +z,
// standing on the floor at y = 0. The lid turns on a hinge at the back. Both
// are slabs, so a ray meets them exactly, with no marching.

const float BASE_H = 0.032;
const vec2 BASE = vec2(0.5, 0.34); // half its size
const float CORNER = 0.035;
const float LID_T = 0.012;
const float LID_LENGTH = 0.665;
const vec2 LID = vec2(0.5, 0.5 * LID_LENGTH);
const float OPEN = 1.92; // radians, from shut
const vec3 HINGE = vec3(0.0, BASE_H, -0.322);
const vec3 LID_ALONG = vec3(0.0, sin(OPEN), cos(OPEN));
const vec3 LID_OUT = vec3(0.0, cos(OPEN), -sin(OPEN));
const vec3 KEY_LIGHT = vec3(-0.33, 0.8, 0.5);

// A ray through a slab from y = 0 to h, a rounded rect of half size b across.
// x: how far along the ray it meets it, y: where, 1 on the face it comes in
// through, 0 on a side, z: how far the ray passes from its outline, less when
// inside. n and at: the normal and the point where it meets it.
vec3 slab(vec3 ro, vec3 rd, float h, vec2 b, out vec3 n, out vec3 at) {
    float t0 = -ro.y / rd.y;
    float t1 = (h - ro.y) / rd.y;
    float tin = max(min(t0, t1), 0.0);
    float tout = max(t0, t1);
    vec3 a = ro + rd * tin;
    vec3 e = ro + rd * tout;
    float da = sdRoundRect(a.xz, b, CORNER);
    float de = sdRoundRect(e.xz, b, CORNER);
    if (tout <= 0.0) {
        n = vec3(0.0, 1.0, 0.0);
        at = a;
        return vec3(1e9, 0.0, 1e9);
    }
    if (da <= 0.0) {
        n = vec3(0.0, -sign(rd.y), 0.0);
        at = a;
        return vec3(tin, 1.0, min(da, de));
    }
    // In through a side: where the outline crosses between the two faces.
    float s = clamp(da / max(da - de, 1e-6), 0.0, 1.0);
    at = mix(a, e, s);
    vec2 g = roundRectNormal(at.xz, b, CORNER);
    n = vec3(g.x, 0.0, g.y);
    return vec3(mix(tin, tout, s), 0.0, min(da, de));
}

// A direction or a point from the hinge, in the lid's own units: x across,
// y out of its back, z from the hinge to its top.
vec3 toLid(vec3 v) {
    return vec3(v.x, dot(v, LID_OUT), dot(v, LID_ALONG));
}

vec3 fromLid(vec3 v) {
    return vec3(v.x, 0.0, 0.0) + v.y * LID_OUT + v.z * LID_ALONG;
}

// The studio the laptop stands in, as its metal sees it: a soft box above, a
// strip of light low in front, and the color of the cluster behind.
vec3 studio(vec3 r) {
    vec3 c = vec3(0.7, 0.75, 0.84) * smoothstep(0.3, 0.9, r.y) * 0.55;
    c += vec3(0.85, 0.9, 1.0) * exp(-abs(r.y - 0.12) * 18.0) * 0.4 * smoothstep(-0.4, 0.6, r.z);
    c += gAccent * smoothstep(0.0, 0.9, -r.z) * smoothstep(-0.2, 0.4, r.y) * 0.35;
    return c;
}

vec3 metal(vec3 n, vec3 rd) {
    vec3 r = reflect(rd, n);
    float facing = max(dot(n, -rd), 0.0);
    float fresnel = pow(1.0 - facing, 4.0);
    vec3 albedo = vec3(0.17, 0.18, 0.2);
    vec3 c = albedo * (0.06 + 0.45 * max(dot(n, normalize(KEY_LIGHT)), 0.0));
    c += albedo * studio(r) * (0.8 + 1.2 * fresnel);
    c += gAccent * pow(1.0 - facing, 2.5) * 0.25;
    return c;
}

// The parts inside, as the light that shows through the deck. q is a point on
// the deck, x across and y toward the front, and aa the size of a pixel there.
// The parts are the same on both sides, so most of them are drawn once, on
// the right, and mirrored.
vec3 insides(vec2 q, float aa) {
    vec3 glow = vec3(0.0);
    float stress = cpuStress(gLoad);
    vec3 heat = heatColor(max(stress, gHasTemp * heatStress(gTemp)));
    vec2 m = vec2(abs(q.x), q.y);

    // The logic board, at the back under the keyboard.
    float board = sdRoundRect(q - vec2(0.0, -0.165), vec2(0.27, 0.14), 0.02);
    glow += vec3(0.4, 0.5, 0.65) * line(board, 0.0025, aa) * 0.16;

    // The processor: the die, its package, and the heat round it.
    vec2 cq = q - vec2(0.0, -0.18);
    float die = sdRoundRect(cq, vec2(0.036), 0.005);
    float pkg = sdRoundRect(cq, vec2(0.064), 0.009);
    glow += heat * fill(die, aa) * (0.6 + 0.8 * stress);
    glow += heat * line(pkg, 0.003, aa) * 0.55;
    float away = max(die, 0.0);
    glow += heat * (exp(-away / 0.045) * (0.12 + 0.6 * stress) + exp(-away / 0.16) * stress * stress * 0.35);

    // The heat pipes, out to the fans, the heat running along them.
    float u = clamp((m.x - 0.066) / 0.2, 0.0, 1.0);
    float flow = 0.75 + 0.25 * sin(u * 28.0 - iTime * (2.0 + 9.0 * stress));
    vec3 pipe = mix(heat, vec3(0.45, 0.75, 1.0), u * 0.6);
    for (int j = 0; j < 2; j++) {
        float z = -0.17 - 0.026 * float(j);
        float d = sdSegment(m, vec2(0.066, z), vec2(0.27, z - 0.012)) - 0.006;
        glow += pipe * (line(d, 0.0025, aa) * 0.6 + fill(d, aa) * flow * (0.08 + 0.4 * stress));
    }

    // The fans, at the back corners: they spin up with the load and the heat,
    // and blur when they're fast.
    vec2 f = m - vec2(0.355, -0.19);
    float r = length(f);
    if (r < 0.095) {
        float spin = clamp(stress * 1.2 + gHasTemp * heatStress(gTemp) * 0.5, 0.0, 1.0);
        glow += vec3(0.45, 0.6, 0.8) * line(r - 0.088, 0.003, aa) * 0.45;
        float a = atan(f.y, f.x) + gFan - r * 14.0;
        float blade = abs(fract(a * 9.0 / TAU) - 0.5);
        float edge = aa / max(r * TAU / 9.0, 1e-4);
        float ring = step(0.022, r) * step(r, 0.08);
        float blades = mix(smoothstep(0.22 + edge, 0.22 - edge, blade), 0.45, spin * spin * 0.85) * ring;
        vec3 air = mix(vec3(0.4, 0.72, 1.0), heat, 0.5 * spin);
        glow += air * (blades * (0.18 + 0.4 * spin) + fill(r - 0.018, aa) * 0.5);
    }

    // The memory: eight chips in front of the processor, lighting up as the
    // memory fills.
    float chip = floor((q.x + 0.14) / 0.035);
    if (chip >= 0.0 && chip < 8.0 && abs(q.y + 0.065) < 0.05) {
        vec3 mem = heatColor(memoryStress(gMemory));
        float d = sdRoundRect(q - vec2(-0.1225 + 0.035 * chip, -0.065), vec2(0.0135, 0.022), 0.003);
        float on = clamp(gMemory * 8.0 - chip, 0.0, 1.0) * gHasMemory;
        glow += mix(vec3(0.075, 0.09, 0.11), mem * (0.55 + 0.3 * on), on) * fill(d, aa);
        glow += mem * exp(-max(d, 0.0) / 0.02) * on * 0.12;
    }

    // The battery: a pack of small cells under the palm rest, filled from the
    // left with the charge. While it charges, a pulse runs through the cells.
    vec3 cell = mix(chargeColor(gCharge), vec3(0.55, 0.68, 0.75), 0.3);
    float pack = sdRoundRect(q - vec2(0.0, 0.19), vec2(0.445, 0.128), 0.014);
    glow += vec3(0.4, 0.5, 0.62) * line(pack, 0.0025, aa) * 0.3;
    vec2 pitch = vec2(0.86 / 16.0, 0.24 / 4.0);
    vec2 k = (q - vec2(-0.43, 0.07)) / pitch;
    vec2 at = floor(k);
    if (at.x >= 0.0 && at.x < 16.0 && at.y >= 0.0 && at.y < 4.0) {
        float d = sdRoundRect((fract(k) - 0.5) * pitch, vec2(0.0205, 0.0235), 0.006);
        float column = (at.x + 0.5) / 16.0;
        float on = clamp((gCharge - at.x / 16.0) * 16.0, 0.0, 1.0) * gHasBattery;
        float pulse = exp(-pow((column - mix(-0.15, gCharge + 0.1, gPulse)) / 0.07, 2.0)) * gCharging;
        float low = gCharge < 0.12 ? 0.55 + 0.45 * sin(iTime * 5.0) : 1.0;
        float shade_ = 0.85 + 0.15 * hash(at);
        glow += vec3(0.35, 0.42, 0.52) * line(d, 0.002, aa) * 0.12;
        glow += cell * fill(d, aa) * on * (0.035 + 0.1 * smoothstep(gCharge - 0.3, gCharge, column) + 0.4 * pulse) * low * shade_;
        glow += cell * line(d, 0.002, aa) * on * 0.22;
    }
    return glow;
}

// The top of the base: smoked glass over the insides, with the keys and the
// trackpad drawn faintly on it, and a bright chamfer round its edge.
vec3 deck(vec2 q, vec3 rd, float aa) {
    vec3 c = vec3(0.012, 0.014, 0.019) + insides(q, aa);

    // The keys, six rows of fourteen, with a space bar.
    vec2 k = (q - vec2(-0.44, -0.285)) / vec2(0.88 / 14.0, 0.28 / 6.0);
    vec2 at = floor(k);
    if (at.x >= 0.0 && at.x < 14.0 && at.y >= 0.0 && at.y < 6.0) {
        vec2 local = (fract(k) - 0.5) * vec2(0.88 / 14.0, 0.28 / 6.0);
        vec2 half_ = vec2(0.0265, 0.0185);
        if (at.y == 5.0 && at.x >= 4.0 && at.x <= 9.0) {
            local.x = q.x - (-0.44 + 7.0 * 0.88 / 14.0);
            half_.x = 3.0 * 0.88 / 14.0 - 0.0049;
        }
        float key = sdRoundRect(local, half_, 0.006);
        c += vec3(0.6, 0.66, 0.75) * line(key, 0.0022, aa) * 0.1 + vec3(0.02, 0.022, 0.026) * fill(key, aa);
    }
    // The trackpad, and the light of the screen on the back of the deck.
    c += vec3(0.6, 0.66, 0.75) * line(sdRoundRect(q - vec2(0.0, 0.19), vec2(0.165, 0.11), 0.016), 0.0025, aa) * 0.12;
    c += vec3(0.25, 0.35, 0.55) * exp(-(q.y + BASE.y) * 10.0) * 0.05;
    // The glass reflects the studio a little, and the chamfer catches it.
    c += studio(reflect(rd, vec3(0.0, 1.0, 0.0))) * 0.05;
    float rim = sdRoundRect(q, BASE, CORNER);
    c += mix(vec3(0.75, 0.8, 0.88), gAccent, 0.35) * line(rim + 0.004, 0.004, aa) * 0.55;
    return c;
}

// The load per core at x, from 0 (a minute ago) to 1 (now).
float history(float x) {
    float f = clamp(x, 0.0, 1.0) * float(HISTORY - 1);
    int i = int(f);
    float a = texelFetch(iChannel3, ivec2(i, 0), 0).r;
    float b = texelFetch(iChannel3, ivec2(min(i + 1, HISTORY - 1), 0), 0).r;
    return mix(a, b, fract(f));
}

// The laptop's screen: a system monitor, with the load of the last minute.
// p is a point on it, which is 1 high and `width` wide, and aa a pixel there.
vec3 screen(vec2 p, float width, float aa) {
    vec3 c = mix(vec3(0.01, 0.014, 0.024), vec3(0.028, 0.04, 0.066), p.y);
    vec3 hue = heatColor(cpuStress(gLoad));
    if (p.y > 0.66 && p.x < 0.55) {
        // The title and the reading, from the atlas, at the screen's scale.
        float keep = px;
        px = aa;
        int g[8] = int[8](0, 0, 0, 0, 0, 0, 0, 0);
        int n = digits(g, 0, int(round(gCpu * 100.0)), 1);
        g[n] = PERCENT;
        ink(c, word(p, W_CPU, vec2(0.08, 0.855), 0.045, 0.0, 1.0), vec3(0.55, 0.6, 0.68), 1.0, 0.0);
        ink(c, text(p, g, n + 1, vec2(0.08, 0.7), 0.1, 0.0, 0.0, true), mix(vec3(1.0), hue, 0.35), 1.0, 0.0);
        px = keep;
    }

    // The graph.
    const float X0 = 0.08;
    const float Y0 = 0.08;
    const float Y1 = 0.6;
    float x1 = width - 0.08;
    float grid = abs(fract((p.y - Y0) / (Y1 - Y0) * 3.0 + 0.5) - 0.5) * (Y1 - Y0) / 3.0;
    c += vec3(0.3, 0.4, 0.55) * clamp(1.0 - grid / aa, 0.0, 1.0) * step(X0, p.x) * step(p.x, x1) * step(Y0 - aa, p.y) * step(p.y, Y1 + aa) * 0.1;
    float u = (p.x - X0) / (x1 - X0);
    if (u >= 0.0 && u <= 1.0 && p.y < Y1 + 0.1) {
        float step_ = 1.0 / float(HISTORY - 1);
        float h = history(u);
        float y = mix(Y0, Y1, clamp(h, 0.0, 1.05) / 1.05);
        float slope = (Y1 - Y0) / 1.05 * (history(u + step_) - h) / (step_ * (x1 - X0));
        vec3 at = heatColor(cpuStress(h));
        c += at * step(p.y, y) * step(Y0, p.y) * mix(0.03, 0.42, smoothstep(Y0, y, p.y));
        float d = abs(p.y - y) / sqrt(1.0 + slope * slope);
        c += mix(at, vec3(1.0), 0.35) * clamp(1.2 - d / aa, 0.0, 1.0) + at * exp(-d / 0.025) * 0.3;
    }
    return c;
}

// The inside of the lid: the screen in a black bezel, with an aluminium edge.
// l is a point on it: x across, y from the hinge.
vec3 lidInside(vec2 l, vec3 n, vec3 rd, float aa) {
    vec3 c = vec3(0.006, 0.007, 0.009);
    vec2 middle = vec2(0.0, 0.345);
    vec2 half_ = vec2(0.47, 0.298);
    float d = sdRoundRect(l - middle, half_, 0.01);
    if (d < aa) {
        vec2 sp = (l - middle + half_) / (2.0 * half_.y);
        c = mix(c, screen(sp, half_.x / half_.y, aa / (2.0 * half_.y)), fill(d, aa));
    }
    c += vec3(0.08, 0.1, 0.12) * fill(length(l - vec2(0.0, 0.654)) - 0.004, aa);
    c += studio(reflect(rd, n)) * 0.08;
    float rim = sdRoundRect(l - vec2(0.0, LID.y), LID, CORNER);
    c += vec3(0.5, 0.54, 0.6) * line(rim + 0.002, 0.003, aa) * 0.5;
    return c;
}

// The floor round the laptop: dark and glossy, lit from above, with a
// platform of light under it, a grid going by, and the laptop in it.
vec3 floorAt(vec3 p, vec3 rd, float aa) {
    vec2 g = p.xz;
    float d = sdRoundRect(g - vec2(0.0, -0.05), vec2(0.5, 0.42), 0.06);
    float spot = exp(-dot(g * vec2(0.75, 1.1), g * vec2(0.75, 1.1)) * 1.4);
    float shadow = smoothstep(-0.03, 0.22, d);
    vec3 c = vec3(0.03, 0.034, 0.044) * spot * (0.25 + 0.75 * shadow);
    c += gAccent * exp(-max(d, 0.0) * 7.0) * (0.05 + 0.08 * cpuStress(gLoad)) * smoothstep(-0.06, 0.03, d);

    // The platform: a disc of light, and two rings round it.
    float r = length(g * vec2(1.0, 1.15) - vec2(0.0, -0.06));
    c += gAccent * (smoothstep(0.8, 0.3, r) * 0.03 + exp(-abs(r - 0.7) / 0.03) * 0.07);
    c += mix(gAccent, vec3(1.0), 0.3) * line(r - 0.7, 0.006, aa) * 0.4;
    c += gAccent * line(r - 0.8, 0.003, aa) * 0.14;

    // The grid, going by faster with the load.
    vec2 off = abs(fract(vec2(g.x, g.y + gFloor * 0.4) / 0.2 + 0.5) - 0.5) * 0.2;
    float lines = max(clamp(1.0 - off.x / aa, 0.0, 1.0), clamp(1.0 - off.y / aa, 0.0, 1.0));
    c += gAccent * lines * exp(-length(g * vec2(0.7, 0.9)) * 1.3) * smoothstep(0.05, 0.012, aa) * shadow * 0.2;

    // The laptop, mirrored: its sides, and the glow of its screen.
    vec3 rr = vec3(rd.x, -rd.y, rd.z);
    vec3 nb;
    vec3 pb;
    vec3 hb = slab(p, rr, BASE_H, BASE, nb, pb);
    vec3 nl;
    vec3 pl;
    vec3 hl = slab(toLid(p - HINGE) - vec3(0.0, 0.0, LID.y), toLid(rr), LID_T, LID, nl, pl);
    vec3 m = vec3(0.0);
    float lid = clamp(0.5 - hl.z / 0.006, 0.0, 1.0);
    if (lid > 0.0) {
        m = mix(m, hl.y > 0.5 && nl.y < 0.0 ? vec3(0.03, 0.045, 0.07) + gAccent * 0.12 : metal(fromLid(nl), rr), lid);
    }
    float base = clamp(0.5 - hb.z / 0.006, 0.0, 1.0);
    if (base > 0.0 && hb.x < hl.x) {
        m = mix(m, metal(nb, rr), base);
    }
    return c + m * 0.32 * exp(-max(pb.y, 0.0) * 2.5);
}

// The laptop and its floor, seen along rd from ro, over `col`.
vec3 stage(vec3 col, vec3 ro, vec3 rd, float fade) {
    // Where the ray meets the floor, the deck and the lid's face, for every
    // pixel, so their sizes on screen can come from derivatives.
    vec3 onFloor = ro + rd * (-ro.y / rd.y);
    vec3 onDeck = ro + rd * ((BASE_H - ro.y) / rd.y);
    vec3 lo = toLid(ro - HINGE);
    vec3 ld = toLid(rd);
    vec3 onLid = lo + ld * (-lo.y / ld.y);
    float aaFloor = length(fwidth(onFloor.xz));
    float aaDeck = length(fwidth(onDeck.xz)) * 0.7;
    float aaLid = length(fwidth(onLid.xz)) * 0.7;

    vec3 nb;
    vec3 pb;
    vec3 hb = slab(ro, rd, BASE_H, BASE, nb, pb);
    vec3 nl;
    vec3 pl;
    vec3 hl = slab(lo - vec3(0.0, 0.0, LID.y), ld, LID_T, LID, nl, pl);
    // At the edge of the stage the derivatives see pixels that never ran
    // this, so only a ray that passes near the laptop gets an edge.
    float fb = clamp(fwidth(hb.z), 1e-6, 0.05);
    float fl = clamp(fwidth(hl.z), 1e-6, 0.05);
    float base = hb.z < 0.05 ? clamp(0.5 - hb.z / fb, 0.0, 1.0) : 0.0;
    float lid = hl.z < 0.05 ? clamp(0.5 - hl.z / fl, 0.0, 1.0) : 0.0;

    if (fade > 0.0 && base + lid < 1.0) {
        col = mix(col, col * 0.6 + floorAt(onFloor, rd, aaFloor), fade);
    }
    vec3 baseColor = vec3(0.0);
    if (base > 0.0) {
        baseColor = hb.y > 0.5 && nb.y > 0.0 ? deck(pb.xz, rd, aaDeck) : metal(nb, rd);
    }
    vec3 lidColor = vec3(0.0);
    if (lid > 0.0) {
        lidColor = hl.y > 0.5 && nl.y < 0.0 ? lidInside(pl.xz + vec2(0.0, LID.y), fromLid(nl), rd, aaLid) : metal(fromLid(nl), rd);
    }
    // The nearer one goes over the other.
    if (hl.x < hb.x) {
        col = mix(mix(col, baseColor, base), lidColor, lid);
    } else {
        col = mix(mix(col, lidColor, lid), baseColor, base);
    }
    return col;
}

// ---------------------------------------------------------------- the rest

// The day of the week, 0 for Monday, from the year, the month (1 to 12) and
// the day.
int weekday(int y, int m, int d) {
    int t[12] = int[12](0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4);
    if (m < 3) {
        y -= 1;
    }
    return (y + y / 4 - y / 100 + y / 400 + t[m - 1] + d + 6) % 7;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec2 p = place(fragCoord);

    vec4 s0 = slot(iChannel2, 0);
    vec4 s1 = slot(iChannel2, 1);
    vec4 s2 = slot(iChannel2, 2);
    vec4 s3 = slot(iChannel2, 3);
    vec4 s4 = slot(iChannel2, 4);
    vec4 s5 = slot(iChannel2, 5);
    gLoad = max(s0.z, 0.0);
    gCpu = clamp(gLoad, 0.0, 1.0);
    gTemp = s0.w;
    gHasTemp = s4.w;
    gMemory = max(s1.z, 0.0);
    gHasMemory = s5.y;
    gCharge = iBattery.w > 0.5 ? clamp(s1.w, 0.0, 1.0) : 1.0;
    gCharging = s4.x;
    gPlugged = s4.y;
    gHasBattery = s5.z;
    gOverload = s4.z;
    gFan = s3.x;
    gFloor = s3.y;
    gPulse = s3.z;
    gMode = s5.x;
    gAccent = heatColor(cpuStress(gLoad));
    vec3 cpuHue = gAccent;
    vec3 memHue = heatColor(memoryStress(gMemory));

    // ----- The glass: near black, lifted in the middle, and lit a little by
    // each dial and by the laptop.
    vec3 col = vec3(0.008, 0.01, 0.014);
    col += vec3(0.016, 0.021, 0.032) * exp(-length(p * vec2(0.55, 1.0)) * 2.2);
    col += gAccent * 0.025 * exp(-length((p - vec2(0.0, -0.05)) * vec2(0.8, 1.6)) * 3.0);
    col += cpuHue * 0.035 * exp(-length(p - gLeft) / R * 1.6);
    col += memHue * 0.035 * gHasMemory * exp(-length(p - gRight) / R * 1.6);

    // ----- The laptop on its floor, between the dials.
    vec2 sq = p - vec2(0.0, -0.03);
    float room = gRight.x - 1.12 * R;
    if (abs(sq.x) < room && sq.y > -0.3 && sq.y < 0.34) {
        float yaw = -0.5 + 0.08 * sin(TAU * iTime / 80.0);
        float pitch = 0.55;
        vec3 target = vec3(0.0, 0.2, -0.08);
        vec3 ro = target + 5.2 * vec3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch));
        vec3 fw = normalize(target - ro);
        vec3 rt = normalize(cross(fw, vec3(0.0, 1.0, 0.0)));
        vec3 up = cross(rt, fw);
        const float FOCAL = 2.5;
        vec3 rd = normalize(sq.x * rt + sq.y * up + FOCAL * fw);
        // The floor fades into the glass away from the laptop.
        float fade = smoothstep(1.0, 0.55, length(sq * vec2(1.0 / room, 1.0 / 0.3))) * step(sq.y, 0.3);
        col = stage(col, ro, rd, fade);
    }

    // ----- The dials, and the lettering that doesn't change.
    dial(col, p, gLeft, s0.x, cpuHue, 1.0);
    dial(col, p, gRight, s1.x, memHue, gHasMemory);
    vec3 tHue = heatColor(heatStress(gTemp));
    vec3 bHue = chargeColor(gCharge);
    gapGauge(col, p, gLeft, s2.x, tHue, gHasTemp, 0.0);
    gapGauge(col, p, gRight, s2.z, bHue, gHasBattery, gCharging);
    vec4 lettering = texelFetch(iChannel1, ivec2(fragCoord), 0);
    col = col * (1.0 - lettering.a) + lettering.rgb;

    // ----- The readings in the dials. Each piece of lettering is drawn only
    // near where it goes.
    readout(col, p, gLeft, int(round(gCpu * 100.0)), true, mix(vec3(0.96), cpuHue, 0.2 + 0.6 * gOverload), 0.2);
    readout(col, p, gRight, int(round(gMemory * 100.0)), gHasMemory > 0.5, vec3(0.96), 0.2);
    if (abs(p.x - gLeft.x - 0.035) < 0.045 && abs(p.y - gLeft.y + 0.052) < 0.018) {
        // The load of the last minute, after the word LOAD.
        float load = isDemo() ? s0.z * 4.0 : min(s0.z * max(iInput.cores, 1.0), 99.99);
        int g[8] = int[8](0, 0, 0, 0, 0, 0, 0, 0);
        int n = digits(g, 0, int(load), 1);
        g[n] = DOT;
        n = digits(g, n + 1, int(fract(load) * 100.0), 2);
        ink(col, text(p, g, n, gLeft + vec2(0.005, -0.06), atLeast(0.0098, 5.0), 0.0, 1.0, true), vec3(0.7, 0.73, 0.78), 1.0, 0.0);
    }
    // The temperature and the battery, in the gaps.
    if (nearGap(p, gLeft)) {
        int g[8] = int[8](MINUS, MINUS, 0, 0, 0, 0, 0, 0);
        int n = gHasTemp > 0.5 ? digits(g, 0, int(round(gTemp)), 1) : 2;
        g[n] = DEGREE;
        g[n + 1] = CELSIUS;
        gapReading(col, p, gLeft, g, n + 2, I_THERMOMETER, mix(vec3(0.85, 0.87, 0.9), tHue, 0.35 * gHasTemp), mix(vec3(0.45, 0.49, 0.55), tHue, gHasTemp));
    }
    if (nearGap(p, gRight)) {
        int g[8] = int[8](MINUS, MINUS, 0, 0, 0, 0, 0, 0);
        int n = 2;
        if (gHasBattery > 0.5) {
            n = digits(g, 0, int(round(gCharge * 100.0)), 1);
            g[n] = PERCENT;
            n++;
        }
        int which = gCharging > 0.5 ? I_CHARGING : gHasBattery > 0.5 ? I_BATTERY : I_PLUG;
        gapReading(col, p, gRight, g, n, which, mix(vec3(0.85, 0.87, 0.9), bHue, 0.35 * gHasBattery), mix(vec3(0.45, 0.49, 0.55), bHue, gHasBattery));
    }

    // ----- The clock and the date, at the top.
    if (abs(p.x) < 0.1 && abs(p.y - 0.39) < 0.04) {
        float secs = iDate.w;
        int g[8] = int[8](0, 0, 0, 0, 0, 0, 0, 0);
        int n = digits(g, 0, int(secs / 3600.0) % 24, 2);
        g[n] = COLON;
        n = digits(g, n + 1, int(mod(secs, 3600.0) / 60.0), 2);
        ink(col, text(p, g, n, vec2(0.0, 0.392), 0.028, 0.5, 1.0, false), vec3(0.92, 0.93, 0.95), 1.0, 0.1);

        int month = int(iDate.y);
        int day = int(iDate.z);
        int wd = weekday(int(iDate.x), month + 1, day);
        float cap = atLeast(0.0088, 4.5);
        float gap = 1.1 * cap;
        float a = wordWidth(W_MON + wd, cap);
        n = digits(g, 0, day, 1);
        float b = textWidth(g, n, cap * 1.05);
        float c = wordWidth(W_JAN + month, cap);
        float x = -0.5 * (a + b + c + 2.0 * gap);
        vec3 dim = vec3(0.48, 0.52, 0.58);
        ink(col, word(p, W_MON + wd, vec2(x, 0.362), cap, 0.0, 3.0), dim, 1.0, 0.0);
        ink(col, text(p, g, n, vec2(x + a + gap, 0.362), cap * 1.05, 0.0, 1.0, true), dim, 1.0, 0.0);
        ink(col, word(p, W_JAN + month, vec2(x + a + b + 2.0 * gap, 0.362), cap, 0.0, 3.0), dim, 1.0, 0.0);
    }

    // ----- The warning lights: off they're a ghost in the lettering, on they
    // glow over it.
    if (abs(p.y - LIGHTS_Y) < 0.02 && abs(abs(p.x) - 0.175) < 0.05) {
        float heat = gHasTemp * smoothstep(84.0, 88.0, gTemp);
        float full = gHasMemory * smoothstep(0.88, 0.9, gMemory);
        float low = gHasBattery * (1.0 - gPlugged) * smoothstep(0.16, 0.14, gCharge);
        float blink = 0.75 + 0.25 * step(0.5, fract(iTime * 1.2));
        vec3 amber = vec3(1.0, 0.62, 0.1);
        vec3 red = vec3(1.0, 0.12, 0.15);
        if (gOverload > 0.01) {
            ink(col, icon(p, I_ENGINE, vec2(-LIGHTS.y, LIGHTS_Y), LIGHT_SIZE * 0.85, 2.0), amber, gOverload, 0.5);
        }
        if (heat > 0.01) {
            ink(col, icon(p, I_HOT, vec2(-LIGHTS.x, LIGHTS_Y), LIGHT_SIZE, 2.0), red, heat, 0.5);
        }
        if (full > 0.01) {
            ink(col, icon(p, I_MEMORY, vec2(LIGHTS.x, LIGHTS_Y), LIGHT_SIZE * 0.85, 2.0), amber, full, 0.5);
        }
        if (low > 0.01) {
            ink(col, icon(p, I_BATTERY_LOW, vec2(LIGHTS.y, LIGHTS_Y), LIGHT_SIZE, 2.0), red, low * blink, 0.5);
        } else if (gCharging > 0.01) {
            ink(col, icon(p, I_CHARGING, vec2(LIGHTS.y, LIGHTS_Y), LIGHT_SIZE, 2.0), vec3(0.2, 1.0, 0.55), gCharging, 0.5);
        }
    }

    // ----- The drive mode, under the laptop: its name, and four segments
    // with a light that slides along them.
    if (abs(p.x) < 0.1 && p.y < -0.35 && p.y > -0.41) {
        // The name dims as the light leaves a segment, and the next one comes
        // up as it gets to the next.
        float nearest = clamp(floor(gMode + 0.5), 0.0, 3.0);
        float shown = smoothstep(0.45, 0.2, abs(gMode - nearest));
        vec3 hue = heatColor(gMode * 0.31 + 0.06);
        ink(col, word(p, W_ECO + int(nearest), vec2(0.0, -0.376), atLeast(0.0105, 5.5), 0.5, 3.0), mix(hue, vec3(1.0), 0.25), shown, 0.3);
        const float W = 0.026;
        const float GAP = 0.006;
        float x = p.x + 1.5 * (W + GAP);
        float i = floor(x / (W + GAP) + 0.5);
        float seg = sdRoundRect(vec2(x - i * (W + GAP), p.y + 0.394), vec2(0.5 * W, 0.0013), 0.0013);
        float on = clamp(1.0 - abs(gMode - i), 0.0, 1.0);
        if (i >= 0.0 && i <= 3.0) {
            col = mix(col, mix(vec3(0.2, 0.22, 0.26), hue, on), clamp(0.5 - seg / px, 0.0, 1.0));
            col += hue * on * exp(-max(seg, 0.0) / 0.005) * 0.25;
        }
    }

    // ----- The trip: how long the dashboard has been on.
    if (p.x > 0.0 && p.x < 0.12 && abs(p.y + 0.44) < 0.016) {
        int secs = int(iTime);
        int g[8] = int[8](0, 0, 0, 0, 0, 0, 0, 0);
        int n = digits(g, 0, secs / 3600, 1);
        g[n] = COLON;
        n = digits(g, n + 1, secs / 60 % 60, 2);
        g[n] = COLON;
        n = digits(g, n + 1, secs % 60, 2);
        ink(col, text(p, g, n, vec2(0.005, -0.447), atLeast(0.0098, 4.5), 0.0, 1.0, true), vec3(0.55, 0.58, 0.64), 1.0, 0.0);
    }

    // ----- A strip of ambient light along the bottom.
    float strip = abs(p.y + 0.478);
    col += gAccent * (exp(-strip / 0.0025) * 0.45 * smoothstep(gHalfWidth, gHalfWidth * 0.2, abs(p.x))
        + exp(-strip / 0.03) * 0.05 * smoothstep(gHalfWidth, 0.0, abs(p.x)));

    // A soft shoulder for the highlights, and a little noise against banding.
    col = 1.0 - exp(-col * 1.25);
    col += (hash(fragCoord + fract(iTime)) - 0.5) / 255.0;
    fragColor = vec4(col, 1.0);
}
