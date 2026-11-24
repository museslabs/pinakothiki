// Dashboard: the shared code. The readings and their colors, the layout, and
// the lettering, for the passes that draw.
//
// The state buffer, a texel each:
//   0: the processor needle (where, how fast), the load per core, and the
//      temperature in degrees (0 without a sensor), eased.
//   1: the memory needle (where, how fast), the memory in use (0 to 1, or -1
//      without the command), and the charge, eased.
//   2: the temperature needle and the battery needle (where, how fast).
//   3: the angle of the fans, the floor going by, and the pulse of the charge.
//   4: charging, on AC power, more load than cores, a temperature sensor: each
//      eased from 0 to 1.
//   5: the drive mode (0 ECO to 3 SPORT+), eased, and whether the memory and a
//      battery are there, eased.

// 1 plays the demo drive even when the commands give values.
#define DEMO 0

const float PI = 3.14159265;
const float TAU = 6.2831853;

// The texels of the history buffer, a half second each (see history.glsl).
const int HISTORY = 120;

vec4 slot(sampler2D s, int i) {
    return texelFetch(s, ivec2(i, 0), 0);
}

// ---------------------------------------------------------------- readings

bool isDemo() {
    return DEMO == 1 || (iInput.cores <= 0.0 && iInput.load.x <= 0.0);
}

// The load per core (above 1 when more is waiting than the cores can run),
// the memory in use from 0 to 1 (-1 without the command), and the temperature
// in degrees (0 without a sensor).
vec3 readings() {
    if (isDemo()) {
        // A drive: idle, a climb to full load with the limiter, and back.
        float t = iTime;
        float busy = 0.5 - 0.5 * cos(TAU * t / 44.0);
        busy = busy * busy * (3.0 - 2.0 * busy);
        float load = 0.04 + 1.1 * busy + 0.05 * sin(t * 1.3) * busy;
        float memory = 0.34 + 0.5 * (0.5 - 0.5 * cos(TAU * t / 70.0));
        return vec3(max(load, 0.0), memory, 41.0 + 52.0 * busy);
    }
    float load = max(iInput.load.x, 0.0) / max(iInput.cores, 1.0);
    float memory = iInput.memory > 0.0 ? clamp(iInput.memory / 100.0, 0.0, 1.0) : -1.0;
    return vec3(load, memory, max(iInput.temperature, 0.0));
}

// How worried each reading is, from 0 (calm) to 1 (at the limit).
float cpuStress(float load) {
    return clamp(load, 0.0, 1.0);
}
float memoryStress(float memory) {
    return smoothstep(0.35, 0.97, memory);
}
float heatStress(float degrees) {
    return smoothstep(40.0, 95.0, degrees);
}

// The color of a stress: ice blue when calm, through white and amber, to red.
vec3 heatColor(float s) {
    s = clamp(s, 0.0, 1.0);
    vec3 c = mix(vec3(0.16, 0.56, 1.0), vec3(0.36, 0.86, 1.0), smoothstep(0.0, 0.25, s));
    c = mix(c, vec3(0.95, 0.94, 0.9), smoothstep(0.25, 0.42, s));
    c = mix(c, vec3(1.0, 0.68, 0.24), smoothstep(0.42, 0.62, s));
    c = mix(c, vec3(1.0, 0.32, 0.12), smoothstep(0.62, 0.82, s));
    c = mix(c, vec3(1.0, 0.05, 0.16), smoothstep(0.82, 1.0, s));
    return c;
}

// The charge: red when low, through amber, to green.
vec3 chargeColor(float charge) {
    vec3 c = mix(vec3(1.0, 0.1, 0.16), vec3(1.0, 0.62, 0.18), smoothstep(0.08, 0.22, charge));
    return mix(c, vec3(0.2, 1.0, 0.62), smoothstep(0.22, 0.45, charge));
}

// ---------------------------------------------------------------- layout
// In units of the screen's height, from its middle, for a 16:9 screen. A
// narrower screen shrinks it all, and a wider one moves the dials apart, up to
// a point.

const float R = 0.2; // the radius of a dial
// A dial's scale starts at the lower left and goes clockwise to the lower
// right, over 250 degrees. The gap at the bottom holds a small gauge.
const float START = 3.7525; // 215 degrees
const float SWEEP = 4.3633; // 250 degrees

// One screen pixel.
float px;
float gHalfWidth;
vec2 gLeft;
vec2 gRight;

// The display nearest the middle of the desktop. With --span the dashboard
// stands on it, rather than across the edge between two displays.
vec4 middleDisplay() {
    vec4 best = vec4(0.0, 0.0, iResolution.xy);
    float nearest = 1e9;
    for (int i = 0; i < 8; i++) {
        vec4 d = iDisplays[i];
        float distance = length(d.xy + 0.5 * d.zw - 0.5 * iResolution.xy);
        if (i < iDisplayCount && distance < nearest - 1.0) {
            best = d;
            nearest = distance;
        }
    }
    return best;
}

vec2 place(vec2 fragCoord) {
    vec4 display = middleDisplay();
    float aspect = display.z / display.w;
    float scale = min(1.0, aspect / 1.7778);
    px = 1.0 / (display.w * scale);
    gHalfWidth = 0.5 * aspect / scale;
    float x = min(0.66, gHalfWidth - 0.29);
    gLeft = vec2(-x, -0.03);
    gRight = vec2(x, -0.03);
    return (fragCoord - display.xy - 0.5 * display.zw) * px;
}

// A size for small lettering: as designed, but never under `pixels` high, so
// that a small wallpaper, such as one in a web page, can still be read.
float atLeast(float size, float pixels) {
    return max(size, pixels * px);
}

// Where a point is along a scale, from 0 at its start to 1 at its end. Past
// the end it goes on above 1, and before the start below 0.
float along(vec2 q) {
    float v = mod(START - atan(q.y, q.x), TAU) / SWEEP;
    return v > 0.5 + 0.5 * TAU / SWEEP ? v - TAU / SWEEP : v;
}

vec2 toward(float v) {
    float a = START - v * SWEEP;
    return vec2(cos(a), sin(a));
}

// ---------------------------------------------------------------- lettering
// labels.png, on iChannel0 of the passes that write, holds signed distance
// fields: 0.5 on the edge of a letter, more inside, less outside, over SPREAD
// pixels each way. Each item is a rect in its pixels, x0, y0, x1, y1, with y
// down, padded by PAD round the ink.
// labels.mjs writes from here...
const vec2 ATLAS = vec2(2048.0, 640.0);
const float SPREAD = 14.0;
const float PAD = 15.0;
const float GLYPH_BASE = 146.0;
const float GLYPH_CAP = 111.0;
const float SMALL_BASE = 48.0;
const float SMALL_CAP = 34.0;
const float WORD_BASE = 48.0;
const float WORD_CAP = 34.0;
const float ICON_MIDDLE = 514.5;
const float ICON_HEIGHT = 97.0;

// 0 1 2 3 4 5 6 7 8 9 % ° . : - C, big and light, then small and heavier.
const vec4 GLYPH[16] = vec4[16](
    vec4(0.0, 0.0, 108.0, 176.0), vec4(110.0, 0.0, 177.0, 176.0), vec4(179.0, 0.0, 280.0, 176.0),
    vec4(282.0, 0.0, 387.0, 176.0), vec4(389.0, 0.0, 502.0, 176.0), vec4(504.0, 0.0, 606.0, 176.0),
    vec4(608.0, 0.0, 711.0, 176.0), vec4(713.0, 0.0, 813.0, 176.0), vec4(815.0, 0.0, 918.0, 176.0),
    vec4(920.0, 0.0, 1023.0, 176.0), vec4(1025.0, 0.0, 1160.0, 176.0), vec4(1162.0, 0.0, 1240.0, 176.0),
    vec4(1242.0, 0.0, 1288.0, 176.0), vec4(1290.0, 0.0, 1336.0, 176.0), vec4(1338.0, 0.0, 1414.0, 176.0),
    vec4(1416.0, 0.0, 1540.0, 176.0));
const vec4 SMALL[16] = vec4[16](
    vec4(0.0, 176.0, 56.0, 242.0), vec4(58.0, 176.0, 102.0, 242.0), vec4(104.0, 176.0, 158.0, 242.0),
    vec4(160.0, 176.0, 215.0, 242.0), vec4(217.0, 176.0, 274.0, 242.0), vec4(276.0, 176.0, 330.0, 242.0),
    vec4(332.0, 176.0, 387.0, 242.0), vec4(389.0, 176.0, 442.0, 242.0), vec4(444.0, 176.0, 498.0, 242.0),
    vec4(500.0, 176.0, 555.0, 242.0), vec4(557.0, 176.0, 622.0, 242.0), vec4(624.0, 176.0, 670.0, 242.0),
    vec4(672.0, 176.0, 709.0, 242.0), vec4(711.0, 176.0, 748.0, 242.0), vec4(750.0, 176.0, 795.0, 242.0),
    vec4(797.0, 176.0, 857.0, 242.0));
const int PERCENT = 10;
const int DEGREE = 11;
const int DOT = 12;
const int COLON = 13;
const int MINUS = 14;
const int CELSIUS = 15;

const vec4 WORD[28] = vec4[28](
    vec4(0.0, 242.0, 135.0, 308.0), vec4(137.0, 242.0, 401.0, 308.0), vec4(403.0, 242.0, 570.0, 308.0),
    vec4(572.0, 242.0, 778.0, 308.0), vec4(780.0, 242.0, 928.0, 308.0), vec4(930.0, 242.0, 1065.0, 308.0),
    vec4(1067.0, 242.0, 1364.0, 308.0), vec4(1366.0, 242.0, 1572.0, 308.0), vec4(1574.0, 242.0, 1811.0, 308.0),
    vec4(1813.0, 242.0, 1959.0, 308.0), vec4(0.0, 308.0, 131.0, 374.0), vec4(133.0, 308.0, 280.0, 374.0),
    vec4(282.0, 308.0, 417.0, 374.0), vec4(419.0, 308.0, 525.0, 374.0), vec4(527.0, 308.0, 653.0, 374.0),
    vec4(655.0, 308.0, 790.0, 374.0), vec4(792.0, 308.0, 920.0, 374.0), vec4(922.0, 308.0, 1045.0, 374.0),
    vec4(1047.0, 308.0, 1188.0, 374.0), vec4(1190.0, 308.0, 1323.0, 374.0), vec4(1325.0, 308.0, 1463.0, 374.0),
    vec4(1465.0, 308.0, 1596.0, 374.0), vec4(1598.0, 308.0, 1723.0, 374.0), vec4(1725.0, 308.0, 1863.0, 374.0),
    vec4(1865.0, 308.0, 1992.0, 374.0), vec4(0.0, 374.0, 139.0, 440.0), vec4(141.0, 374.0, 279.0, 440.0),
    vec4(281.0, 374.0, 414.0, 440.0));
const int W_CPU = 0;
const int W_MEMORY = 1;
const int W_LOAD = 2;
const int W_IN_USE = 3;
const int W_TRIP = 4;
const int W_ECO = 5;
const int W_COMFORT = 6;
const int W_SPORT = 7;
const int W_SPORT_PLUS = 8;
const int W_MON = 9;
const int W_TUE = 10;
const int W_WED = 11;
const int W_THU = 12;
const int W_FRI = 13;
const int W_SAT = 14;
const int W_SUN = 15;
const int W_JAN = 16;
const int W_FEB = 17;
const int W_MAR = 18;
const int W_APR = 19;
const int W_MAY = 20;
const int W_JUN = 21;
const int W_JUL = 22;
const int W_AUG = 23;
const int W_SEP = 24;
const int W_OCT = 25;
const int W_NOV = 26;
const int W_DEC = 27;

const vec4 ICON[8] = vec4[8](
    vec4(0.0, 440.0, 93.0, 580.0), vec4(95.0, 440.0, 188.0, 580.0), vec4(190.0, 440.0, 278.0, 580.0),
    vec4(280.0, 440.0, 369.0, 580.0), vec4(371.0, 440.0, 464.0, 580.0), vec4(466.0, 440.0, 559.0, 580.0),
    vec4(561.0, 440.0, 640.0, 580.0), vec4(642.0, 440.0, 731.0, 580.0));
const int I_ENGINE = 0;
const int I_HOT = 1;
const int I_BATTERY_LOW = 2;
const int I_CHARGING = 3;
const int I_MEMORY = 4;
const int I_PLUG = 5;
const int I_THERMOMETER = 6;
const int I_BATTERY = 7;
// ...to here.

// How far each glyph moves the next one on, in cap heights. The digits all
// take the same room, so a changing number holds still.
const float ADVANCE[16] = float[16](
    0.8, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8,
    1.1, 0.5, 0.33, 0.36, 0.62, 0.94);

// How far out, in screen pixels, the last item drawn from the atlas has a
// distance at all: a glow must fade out before it.
float gReach = 1.0;

// The distance in screen pixels from p to an item of the atlas, less inside.
// `origin`, in atlas pixels, lands on `at`, and `scale` is layout units for
// each atlas pixel. `bold`, in atlas pixels, makes the strokes heavier.
float atlasDist(vec2 p, vec4 r, vec2 origin, vec2 at, float scale, float bold) {
    vec2 a = origin + vec2(p.x - at.x, at.y - p.y) / scale;
    if (a.x < r.x || a.x > r.z || a.y < r.y || a.y > r.w) {
        return 1e3;
    }
    float k = px / scale;
    gReach = max((SPREAD - bold) / k - 0.5, 0.5);
    float s = textureLod(iChannel0, vec2(a.x, ATLAS.y - a.y) / ATLAS, max(log2(k) - 0.5, 0.0)).r;
    return ((0.5 - s) * 2.0 * SPREAD - bold) / k;
}

float wordWidth(int w, float cap) {
    vec4 r = WORD[w];
    return (r.z - r.x - 2.0 * PAD) * cap / WORD_CAP;
}

// A word, with its baseline at `at`, and `align` of its width there: 0 puts
// its left there, 0.5 its middle, 1 its right.
float word(vec2 p, int w, vec2 at, float cap, float align, float bold) {
    vec4 r = WORD[w];
    float scale = cap / WORD_CAP;
    float width = (r.z - r.x - 2.0 * PAD) * scale;
    return atlasDist(p, r, vec2(r.x + PAD, r.y + WORD_BASE), at - vec2(align * width, 0.0), scale, bold);
}

float textWidth(int g[8], int n, float cap) {
    float w = 0.0;
    for (int i = 0; i < 8; i++) {
        if (i >= n) {
            break;
        }
        w += ADVANCE[g[i]];
    }
    return w * cap;
}

// Up to 8 glyphs, placed like a word: from the big light set, or with
// `small` from the small heavier one. Caps of a few pixels always come from
// the small set: from the big one, they'd come from mipmaps so small that
// the glyphs blur together.
float text(vec2 p, int g[8], int n, vec2 at, float cap, float align, float bold, bool small) {
    small = small || cap < 14.0 * px;
    float total = textWidth(g, n, cap) / cap;
    float x = (p.x - at.x) / cap + align * total;
    float y = (p.y - at.y) / cap;
    if (x < -0.4 || x > total + 0.4 || y < -0.5 || y > 1.5) {
        return 1e3;
    }
    float d = 1e3;
    float left = 0.0;
    float scale = cap / (small ? SMALL_CAP : GLYPH_CAP);
    float base = small ? SMALL_BASE : GLYPH_BASE;
    for (int i = 0; i < 8; i++) {
        if (i >= n) {
            break;
        }
        float a = ADVANCE[g[i]];
        if (x > left - 0.4 && x < left + a + 0.4) {
            vec4 r = small ? SMALL[g[i]] : GLYPH[g[i]];
            vec2 c = vec2(at.x + (left + 0.5 * a - align * total) * cap, at.y);
            d = min(d, atlasDist(p, r, vec2(0.5 * (r.x + r.z), r.y + base), c, scale, bold));
        }
        left += a;
    }
    return d;
}

// Writes the digits of v into g from n on, at least `least` of them, and
// gives the new length.
int digits(inout int g[8], int n, int v, int least) {
    v = max(v, 0);
    int count = max(v >= 1000 ? 4 : v >= 100 ? 3 : v >= 10 ? 2 : 1, least);
    int p = 1;
    for (int i = 1; i < 4; i++) {
        if (i < count) {
            p *= 10;
        }
    }
    for (int i = 0; i < 4; i++) {
        if (i >= count || n >= 8) {
            break;
        }
        g[n] = (v / p) % 10;
        n++;
        p /= 10;
    }
    return n;
}

float icon(vec2 p, int i, vec2 middle, float height, float bold) {
    vec4 r = ICON[i];
    return atlasDist(p, r, vec2(0.5 * (r.x + r.z), ICON_MIDDLE), middle, height / ICON_HEIGHT, bold);
}

// Paints a shape of distance d (in pixels) in `color`, with a glow round it.
void ink(inout vec3 col, float d, vec3 color, float alpha, float glow) {
    float a = clamp(0.5 - d, 0.0, 1.0);
    float halo = 1.0 - smoothstep(0.0, gReach, max(d, 0.0));
    col = mix(col, color, a * alpha);
    col += color * glow * halo * halo * (1.0 - a) * alpha;
}

// The places of the warning lights, either side of the clock.
const vec2 LIGHTS = vec2(0.15, 0.2);
const float LIGHTS_Y = 0.405;
const float LIGHT_SIZE = 0.022;
