// The match: the sky and the sea, the stage, both fighters, the sparks of
// the hits, and the damage of each fighter at the bottom.
// iChannel0 = the game (game.glsl).

const vec3 INK = vec3(0.1, 0.08, 0.09);
const vec3 SKIN = vec3(0.96, 0.75, 0.6);
const vec3 NAVY = vec3(0.13, 0.17, 0.33);
const vec3 SHIRT = vec3(0.97, 0.96, 0.93);
const vec3 FUR = vec3(0.95, 0.58, 0.24);
const vec3 FUR_DARK = vec3(0.78, 0.4, 0.14);
const vec3 BANDANA = vec3(0.86, 0.2, 0.18);
const vec3 AEGEAN = vec3(0.13, 0.36, 0.7);

float px;

// ---- helpers ----------------------------------------------------------------

float hash2(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), u.x),
               mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), u.x), u.y);
}

vec2 rot(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float ellipse(vec2 p, vec2 r) {
    // Close enough for small shapes: the distance in the scaled space, scaled back.
    float k = length(p / r);
    return (k - 1.0) * min(r.x, r.y);
}

float box(vec2 p, vec2 b, float r) {
    vec2 d = abs(p) - b + r;
    return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
}

float seg(vec2 p, vec2 a, vec2 b) {
    vec2 ab = b - a;
    return length(p - a - ab * clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0));
}

// A triangle with its base on y = 0, `w` to each side, and its tip at (0, h).
float tri(vec2 p, float w, float h) {
    vec2 n = normalize(vec2(h, w));
    return max(dot(vec2(abs(p.x) - w, p.y), n), -p.y);
}

void put(inout vec3 col, float d, vec3 c) {
    col = mix(col, c, clamp(0.5 - d / px, 0.0, 1.0));
}

void putAlpha(inout vec3 col, float d, vec3 c, float a) {
    col = mix(col, c, clamp(0.5 - d / px, 0.0, 1.0) * a);
}

// ---- the world -----------------------------------------------------------------

vec3 background(vec2 w, float dark) {
    vec3 top = mix(vec3(0.42, 0.66, 0.9), vec3(0.06, 0.07, 0.18), dark);
    vec3 horizon = mix(vec3(0.97, 0.88, 0.72), vec3(0.42, 0.25, 0.33), dark);
    vec3 col = mix(horizon, top, smoothstep(-0.1, 1.1, w.y));

    vec2 sun = vec2(0.95, 0.55);
    float r = length(w - sun);
    col += mix(vec3(1.0, 0.94, 0.78), vec3(0.95, 0.9, 1.0), dark)
         * (smoothstep(0.105, 0.1, r) * mix(1.0, 0.85, dark) + 0.22 * exp(-r * 4.0));
    if (dark > 0.5) {
        vec2 cellId = floor(w * 40.0);
        float star = step(0.985, hash2(cellId)) * smoothstep(0.0, 0.5, w.y);
        col += star * smoothstep(0.004, 0.0, length(w - (cellId + 0.5) / 40.0)) * (0.6 + 0.4 * sin(iTime * 2.0 + cellId.x));
    }
    // Clouds drift past.
    float cloud = smoothstep(0.55, 0.8, noise(vec2(w.x * 1.6 + iTime * 0.02, w.y * 4.0)) * 0.7 + noise(w * 5.0 + iTime * 0.03) * 0.3);
    col = mix(col, mix(vec3(1.0), vec3(0.32, 0.3, 0.42), dark), cloud * 0.6 * smoothstep(0.1, 0.4, w.y));

    // Islands on the horizon.
    float horizonY = -0.1;
    float isles = 0.05 * smoothstep(0.35, 0.0, abs(w.x + 1.15)) + 0.035 * smoothstep(0.25, 0.0, abs(w.x - 1.4))
                + 0.02 * smoothstep(0.2, 0.0, abs(w.x + 0.45));
    if (w.y > horizonY && w.y < horizonY + isles) {
        col = mix(col, mix(vec3(0.6, 0.6, 0.72), vec3(0.2, 0.15, 0.25), dark), 0.85);
    }
    // The sea, with the sun on it.
    if (w.y < horizonY) {
        float depth = horizonY - w.y;
        vec3 near = mix(vec3(0.05, 0.3, 0.5), vec3(0.03, 0.06, 0.14), dark);
        vec3 far = mix(vec3(0.3, 0.6, 0.75), vec3(0.15, 0.13, 0.26), dark);
        col = mix(far, near, smoothstep(0.0, 0.8, depth));
        float waves = noise(vec2(w.x * 6.0 / (depth + 0.15), depth * 40.0 - iTime * 0.8));
        col += smoothstep(0.72, 0.9, waves) * 0.12 * mix(1.0, 0.5, dark);
        float glitter = smoothstep(0.3, 0.0, abs(w.x - sun.x) - depth * 0.15) * smoothstep(0.8, 0.95, waves);
        col += glitter * mix(vec3(1.0, 0.9, 0.7), vec3(0.8, 0.8, 1.0), dark) * 0.5;
    }
    return col;
}

// The Greek key, white on the blue band. `p` is in units of the band height.
float meander(vec2 p) {
    vec2 c = floor(vec2(p.x * 5.0, p.y * 5.0));
    if (c.y < 0.0 || c.y > 4.0) {
        return 0.0;
    }
    int col = int(mod(c.x, 5.0));
    int row = int(c.y);
    int bits = row == 0 ? 31 : (row == 1 ? 1 : (row == 2 ? 13 : (row == 3 ? 9 : 15)));
    return float((bits >> col) & 1);
}

vec3 stage(vec3 col, vec2 w, float dark) {
    // The floating rock under the stage.
    float y = w.y;
    if (y < STAGE_BOTTOM + 0.01 && y > -1.05) {
        float t = clamp((y + 1.0) / (STAGE_BOTTOM + 1.0), 0.0, 1.0);
        float half_ = (STAGE_EDGE - 0.04) * pow(t, 0.7) + 0.03 * (noise(vec2(y * 18.0, 3.0)) - 0.5);
        float d = abs(w.x) - half_;
        vec3 rock = mix(vec3(0.55, 0.45, 0.38), vec3(0.32, 0.25, 0.22), smoothstep(0.0, 0.4, STAGE_BOTTOM - y));
        rock *= 0.85 + 0.15 * noise(vec2(w.x * 30.0, y * 8.0));
        rock *= mix(1.0, 0.45, dark);
        put(col, d, rock);
    }
    // Olive leaves hang over the edge of the rock.
    float bush = 1e3;
    for (int i = 0; i < 7; i++) {
        float x = -0.7 + float(i) * 0.235;
        bush = min(bush, length(w - vec2(x, STAGE_BOTTOM - 0.015)) - 0.035 - 0.01 * hash2(vec2(float(i))));
    }
    put(col, bush, mix(vec3(0.38, 0.5, 0.26), vec3(0.14, 0.2, 0.12), dark));

    // The whitewashed slab, with a blue band and the key on it.
    float slab = box(w - vec2(0.0, 0.5 * (STAGE_TOP + STAGE_BOTTOM)), vec2(STAGE_EDGE, 0.5 * (STAGE_TOP - STAGE_BOTTOM)), 0.012);
    vec3 white = mix(vec3(0.97, 0.95, 0.9), vec3(0.62, 0.62, 0.68), dark);
    put(col, slab, white * (0.92 + 0.08 * noise(w * 60.0)));
    float bandTop = STAGE_TOP - 0.035;
    float bandHeight = 0.07;
    if (w.y < bandTop && w.y > bandTop - bandHeight && abs(w.x) < STAGE_EDGE - 0.004) {
        vec3 band = mix(AEGEAN, vec3(0.08, 0.16, 0.35), dark);
        float key = meander(vec2((w.x + 10.0) / bandHeight * 0.8, (w.y - (bandTop - bandHeight * 0.9)) / (bandHeight * 0.8)));
        col = mix(band, white, key);
    }
    put(col, max(abs(w.y - STAGE_TOP + 0.004) - 0.004, abs(w.x) - STAGE_EDGE + 0.006), mix(vec3(1.0), vec3(0.75), dark));

    // The wooden platforms, and the small slab on top.
    for (int i = 0; i < 3; i++) {
        vec3 pl = PLATFORM[i];
        vec2 c = vec2(0.5 * (pl.x + pl.y), pl.z - 0.018);
        float d = box(w - c, vec2(0.5 * (pl.y - pl.x), 0.018), 0.008);
        col *= 1.0 - 0.12 * smoothstep(0.05, 0.0, box(w - c + vec2(0.0, 0.04), vec2(0.5 * (pl.y - pl.x) - 0.02, 0.006), 0.006));
        if (i < 2) {
            vec3 wood = mix(vec3(0.62, 0.42, 0.26), vec3(0.3, 0.2, 0.15), dark);
            wood *= 0.85 + 0.15 * noise(vec2(w.x * 4.0, w.y * 120.0));
            wood *= 1.0 - 0.3 * smoothstep(0.004, 0.0, abs(fract((w.x - pl.x) / 0.06) - 0.5) * 0.06 - 0.027);
            put(col, d, wood);
        } else {
            put(col, d, white);
            put(col, box(w - c + vec2(0.0, 0.008), vec2(0.5 * (pl.y - pl.x) - 0.004, 0.005), 0.0), mix(AEGEAN, vec3(0.08, 0.16, 0.35), dark));
        }
    }
    return col;
}

// ---- the fighters ---------------------------------------------------------------

// Where the striking hand or foot is, from the feet, while attack `kind` is
// `t` seconds in, and how far it reaches (0 to 1).
vec3 reach(float kind, float t) {
    Attack a = attackOf(kind);
    float out_ = smoothstep(a.window.x - 0.05, a.window.x, t) * (1.0 - smoothstep(a.window.y, a.total, t));
    return vec3(a.box.xy, out_);
}

// The fisherman, with `q` from his feet and +x the way he faces.
void fisherman(inout vec3 col, vec2 q, Fighter f, bool portrait) {
    float run = f.grounded > 0.5 ? sin(f.walk) : 0.0;
    float air = 1.0 - f.grounded;
    vec3 r = reach(f.attack, f.attackTime);

    vec2 backFoot = vec2(-0.026 - 0.018 * run, 0.012 + 0.01 * max(0.0, -run) + air * 0.012);
    vec2 frontFoot = vec2(0.03 + 0.018 * run, 0.012 + 0.01 * max(0.0, run) + air * 0.006);
    if (f.attack == SWEEP) frontFoot = mix(frontFoot, vec2(0.1, 0.03), r.z);
    if (f.attack == SPIKE) {
        backFoot = mix(backFoot, vec2(-0.012, -0.01), r.z);
        frontFoot = mix(frontFoot, vec2(0.012, -0.012), r.z);
    }
    vec2 backHand = vec2(-0.052, 0.072);
    vec2 frontHand = vec2(0.056, 0.068 + 0.006 * run);
    if (f.attack == JAB || f.attack == UPPER || f.attack == RISE) frontHand = mix(frontHand, r.xy, r.z);
    if (f.attack == SPECIAL) {
        float wind = smoothstep(0.0, 0.2, f.attackTime) * (1.0 - r.z);
        frontHand = mix(frontHand, vec2(-0.03, 0.12), wind);
        frontHand = mix(frontHand, vec2(0.075, 0.09), r.z);
    }
    vec2 head = vec2(0.006, 0.138);

    // The outline first, then the parts on top of it.
    float body = ellipse(q - vec2(0.0, 0.066), vec2(0.053, 0.05));
    float outline = min(min(body, length(q - head) - 0.043), box(q - vec2(-0.004, 0.172), vec2(0.047, 0.018), 0.012));
    outline = min(outline, min(ellipse(q - backFoot, vec2(0.026, 0.014)), ellipse(q - frontFoot, vec2(0.026, 0.014))));
    outline = min(outline, min(length(q - backHand) - 0.017, length(q - frontHand) - 0.018));
    outline = min(outline, length(q - vec2(0.046, 0.132)) - 0.014);
    if (!portrait) put(col, outline - 0.005, INK);

    put(col, ellipse(q - backFoot, vec2(0.026, 0.014)), vec3(0.15));
    put(col, length(q - backHand) - 0.017, SKIN * 0.92);
    // A striped shirt, and navy trousers.
    float stripes = step(0.0, sin(q.y * 200.0));
    put(col, body, q.y < 0.034 ? NAVY : mix(SHIRT, NAVY * 1.3, stripes * 0.85));
    put(col, ellipse(q - frontFoot, vec2(0.026, 0.014)), vec3(0.15));

    // The head: skin, ear, eye, nose, and a big white moustache.
    put(col, length(q - head) - 0.043, SKIN);
    put(col, length(q - vec2(-0.014, 0.134)) - 0.009, SKIN * 0.88);
    if (f.stun > 0.0) {
        float x = min(seg(q, vec2(0.022, 0.14), vec2(0.032, 0.151)), seg(q, vec2(0.022, 0.151), vec2(0.032, 0.14)));
        put(col, x - 0.0025, INK);
    } else {
        put(col, ellipse(q - vec2(0.029, 0.145), vec2(0.0055, 0.0085)), INK);
    }
    put(col, seg(q, vec2(0.02, 0.157), vec2(0.04, 0.156)) - 0.0035, vec3(0.97));
    put(col, ellipse(q - vec2(0.03, 0.118), vec2(0.03, 0.012)), vec3(0.97));
    put(col, ellipse(q - vec2(0.012, 0.114), vec2(0.016, 0.01)), vec3(0.97));
    put(col, length(q - vec2(0.046, 0.132)) - 0.014, mix(SKIN, vec3(0.95, 0.5, 0.45), 0.35));
    // The fisherman's cap: navy, with a black peak and a braid.
    put(col, box(q - vec2(-0.004, 0.172), vec2(0.047, 0.018), 0.012), NAVY);
    put(col, box(rot(q - vec2(0.045, 0.158), -0.12), vec2(0.024, 0.0045), 0.003), INK);
    put(col, seg(q, vec2(0.0, 0.162), vec2(0.04, 0.162)) - 0.0018, vec3(0.85, 0.7, 0.3));

    // His special: a big fish, swung.
    if (f.attack == SPECIAL) {
        float swing = mix(2.2, -0.5, r.z) - smoothstep(0.0, 0.2, f.attackTime) * 0.4 * (1.0 - r.z);
        vec2 fq = rot(q - frontHand, -swing);
        float fish = ellipse(fq - vec2(0.055, 0.0), vec2(0.05, 0.018));
        fish = min(fish, tri(rot(fq - vec2(0.002, 0.0), 1.5708), 0.022, 0.025));
        put(col, fish - 0.004, INK);
        put(col, fish, mix(vec3(0.62, 0.72, 0.8), vec3(0.3, 0.42, 0.55), step(0.004, fq.y)));
        put(col, length(fq - vec2(0.088, 0.004)) - 0.003, INK);
    }
    put(col, length(q - frontHand) - 0.018, SKIN);
}

// The cat, with `q` from her feet and +x the way she faces.
void cat(inout vec3 col, vec2 q, Fighter f, bool portrait) {
    float run = f.grounded > 0.5 ? sin(f.walk) : 0.0;
    float air = 1.0 - f.grounded;
    vec3 r = reach(f.attack, f.attackTime);

    vec2 backFoot = vec2(-0.024 - 0.016 * run, 0.01 + 0.01 * max(0.0, -run) + air * 0.012);
    vec2 frontFoot = vec2(0.026 + 0.016 * run, 0.01 + 0.01 * max(0.0, run) + air * 0.006);
    if (f.attack == SWEEP) frontFoot = mix(frontFoot, vec2(0.1, 0.03), r.z);
    if (f.attack == SPIKE) {
        backFoot = mix(backFoot, vec2(-0.01, -0.01), r.z);
        frontFoot = mix(frontFoot, vec2(0.01, -0.012), r.z);
    }
    vec2 frontPaw = vec2(0.05, 0.062 + 0.005 * run);
    if (f.attack == JAB || f.attack == UPPER || f.attack == RISE || f.attack == SPECIAL) frontPaw = mix(frontPaw, r.xy, r.z);
    vec2 head = vec2(0.012, 0.13);

    // The tail, as a chain that sways.
    float tail = 1e3;
    vec2 last = vec2(-0.04, 0.04);
    for (int i = 1; i <= 5; i++) {
        float t = float(i) / 5.0;
        vec2 next = vec2(-0.04 - 0.045 * t + 0.012 * sin(iTime * 3.0 + t * 2.0) * t, 0.04 + 0.085 * t * t + 0.02 * t);
        tail = min(tail, seg(q, last, next) - mix(0.011, 0.007, t));
        last = next;
    }
    float body = ellipse(q - vec2(0.0, 0.062), vec2(0.047, 0.046));
    float ears = min(tri(rot(q - vec2(-0.016, 0.16), 0.25), 0.017, 0.032), tri(rot(q - vec2(0.03, 0.163), -0.2), 0.017, 0.032));
    float outline = min(min(body, length(q - head) - 0.045), min(tail, ears));
    outline = min(outline, min(ellipse(q - backFoot, vec2(0.018, 0.012)), ellipse(q - frontFoot, vec2(0.018, 0.012))));
    outline = min(outline, length(q - frontPaw) - 0.015);
    if (!portrait) put(col, outline - 0.005, INK);

    put(col, tail, FUR);
    put(col, max(tail, length(q - last) - 0.02), FUR_DARK);
    put(col, ellipse(q - backFoot, vec2(0.018, 0.012)), vec3(0.97));
    put(col, body, FUR);
    put(col, ellipse(q - vec2(0.022, 0.055), vec2(0.022, 0.03)), vec3(0.98, 0.95, 0.9));
    put(col, ellipse(q - frontFoot, vec2(0.018, 0.012)), vec3(0.97));
    // A red bandana, knotted at the back.
    put(col, box(q - vec2(0.006, 0.097), vec2(0.036, 0.008), 0.006), BANDANA);
    put(col, tri(rot(q - vec2(-0.03, 0.1), 2.0), 0.01, 0.022), BANDANA * 0.85);

    put(col, ears, FUR);
    put(col, tri(rot(q - vec2(0.03, 0.166), -0.2), 0.009, 0.02), vec3(0.95, 0.65, 0.65));
    put(col, length(q - head) - 0.045, FUR);
    // Stripes on her forehead.
    for (int i = 0; i < 3; i++) {
        float x = 0.0 + float(i) * 0.012;
        put(col, seg(q, vec2(x, 0.172), vec2(x - 0.004, 0.155)) - 0.0025, FUR_DARK);
    }
    put(col, ellipse(q - vec2(0.044, 0.116), vec2(0.018, 0.012)), vec3(0.98, 0.95, 0.9));
    put(col, length(q - vec2(0.058, 0.123)) - 0.005, vec3(0.92, 0.5, 0.55));
    if (f.stun > 0.0) {
        float x = min(seg(q, vec2(0.027, 0.13), vec2(0.039, 0.143)), seg(q, vec2(0.027, 0.143), vec2(0.039, 0.13)));
        put(col, x - 0.0025, INK);
    } else {
        put(col, ellipse(q - vec2(0.033, 0.137), vec2(0.008, 0.01)), vec3(0.45, 0.75, 0.3));
        put(col, ellipse(q - vec2(0.035, 0.137), vec2(0.0022, 0.0085)), INK);
    }
    // Whiskers.
    for (int i = 0; i < 2; i++) {
        float y = 0.118 - float(i) * 0.008;
        put(col, seg(q, vec2(0.05, y), vec2(0.085, y + 0.006 - float(i) * 0.012)) - 0.0008, vec3(0.98));
    }
    put(col, length(q - frontPaw) - 0.015, vec3(0.97));

    // Her special: three claw marks.
    if (f.attack == SPECIAL && r.z > 0.05) {
        for (int i = 0; i < 3; i++) {
            vec2 c = vec2(0.09, 0.09 + (float(i) - 1.0) * 0.03);
            vec2 d = q - c;
            float arc = abs(length(d - vec2(-0.06, 0.0)) - 0.065) - 0.004 * r.z;
            arc = max(arc, abs(d.y) - 0.022);
            putAlpha(col, arc, vec3(1.0), r.z);
        }
    }
}

void drawFighter(inout vec3 col, vec2 w, Fighter f, int who) {
    if (f.respawn > 0.0 || f.stocks <= 0.0) {
        return;
    }
    vec2 q = w - f.pos;
    // The halo it floats on after it comes back.
    if (f.hover > 0.0) {
        float halo = ellipse(q + vec2(0.0, 0.01), vec2(0.07, 0.015));
        putAlpha(col, halo, vec3(1.0, 0.95, 0.8), 0.8);
    }
    // A launch leaves a trail.
    if (f.stun > 0.0 && length(f.vel) > 1.5) {
        vec2 c = HURT;
        float trail = seg(q, c, c - f.vel * 0.08) - 0.03;
        putAlpha(col, trail, vec3(1.0), 0.35 * smoothstep(1.5, 3.0, length(f.vel)));
    }
    // A squash on landing, a lean while running, and the spin while flying.
    float squash = exp(-(iTime - f.landedAt) * 16.0) * 0.18;
    q.y /= 1.0 - squash;
    q.x /= 1.0 + squash * 0.6;
    q = rot(q - HURT, -(f.spin - f.vel.x * 0.12 * f.grounded)) + HURT;
    q.x *= f.facing;
    // Blinks while it cannot be hit.
    if (f.safe > 0.0 && fract(iTime * 8.0) < 0.35) {
        return;
    }
    vec3 before = col;
    if (who == 0) fisherman(col, q, f, false); else cat(col, q, f, false);
    // A flash of white just after a hit.
    float flash = exp(-(iTime - f.hitAt) * 18.0);
    col = mix(col, vec3(1.0), flash * step(0.001, length(col - before)) * 0.8);
}

// ---- the numbers ------------------------------------------------------------------

// A segment display: bits a to g are 1, 2, 4, 8, 16, 32, 64. `p` is in
// units of the glyph height, from its middle.
float glyph(vec2 p, int bits) {
    float d = 1e3;
    float g = 0.07;
    if ((bits & 1) != 0) d = min(d, seg(p, vec2(-0.25 + g, 0.5), vec2(0.25 - g, 0.5)));
    if ((bits & 2) != 0) d = min(d, seg(p, vec2(0.25, 0.5 - g), vec2(0.25, g)));
    if ((bits & 4) != 0) d = min(d, seg(p, vec2(0.25, -g), vec2(0.25, -0.5 + g)));
    if ((bits & 8) != 0) d = min(d, seg(p, vec2(-0.25 + g, -0.5), vec2(0.25 - g, -0.5)));
    if ((bits & 16) != 0) d = min(d, seg(p, vec2(-0.25, -g), vec2(-0.25, -0.5 + g)));
    if ((bits & 32) != 0) d = min(d, seg(p, vec2(-0.25, 0.5 - g), vec2(-0.25, g)));
    if ((bits & 64) != 0) d = min(d, seg(p, vec2(-0.25 + g, 0.0), vec2(0.25 - g, 0.0)));
    return d - 0.075;
}

int digitBits(int n) {
    if (n == 0) return 63;
    if (n == 1) return 6;
    if (n == 2) return 91;
    if (n == 3) return 79;
    if (n == 4) return 102;
    if (n == 5) return 109;
    if (n == 6) return 125;
    if (n == 7) return 7;
    if (n == 8) return 127;
    return 111;
}

// A number of up to three digits, right-aligned at `at`, `size` tall.
float number(vec2 p, vec2 at, float size, int n) {
    float d = 1e3;
    int v = n;
    for (int i = 0; i < 3; i++) {
        if (i > 0 && v == 0) {
            break;
        }
        vec2 g = (p - at + vec2(float(i) * size * 0.68 + size * 0.3, 0.0)) / size;
        d = min(d, glyph(g, digitBits(v - (v / 10) * 10)) * size);
        v /= 10;
    }
    return d;
}

// "1P", "2P", or "CPU", `size` tall, from its left edge.
float tag(vec2 p, vec2 at, float size, int who, bool cpu) {
    vec2 g = (p - at) / size - vec2(0.3, 0.0);
    if (cpu) {
        float d = glyph(g, 57);
        d = min(d, glyph(g - vec2(0.68, 0.0), 115));
        d = min(d, glyph(g - vec2(1.36, 0.0), 62));
        return d * size;
    }
    return min(glyph(g, who == 0 ? 6 : 91), glyph(g - vec2(0.68, 0.0), 115)) * size;
}

// ---- the picture -------------------------------------------------------------------

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    Fighter f[2];
    f[0] = loadFighter(iChannel0, 0);
    f[1] = loadFighter(iChannel0, 1);
    Match m = loadMatch(iChannel0);
    float dark = iColorScheme;

    float aspect = iResolution.x / iResolution.y;
    // The view is 1.75 units tall and a little below the middle of the world.
    // Narrow screens see more, so the whole stage fits.
    float zoom = max(0.875, 1.6 / aspect);
    vec2 screen = (fragCoord - 0.5 * iResolution.xy) / iResolution.y * 2.0;
    px = 2.0 * zoom / iResolution.y;
    float shake = m.hitPower * exp(-(iTime - m.hitAt) * 14.0) * 0.01;
    vec2 w = screen * zoom + vec2(0.0, -0.1) + shake * vec2(sin(iTime * 91.0), cos(iTime * 77.0));

    vec3 col = background(w, dark);
    col = stage(col, w, dark);

    // Shadows on the stage.
    for (int i = 0; i < 2; i++) {
        if (f[i].respawn <= 0.0 && f[i].stocks > 0.0 && abs(f[i].pos.x) < STAGE_EDGE && f[i].pos.y >= STAGE_TOP - 0.01) {
            float h = f[i].pos.y - STAGE_TOP;
            float s = ellipse(w - vec2(f[i].pos.x, STAGE_TOP + 0.004), vec2(0.05 / (1.0 + h * 2.0), 0.008));
            col *= 1.0 - 0.3 * clamp(0.5 - s / px, 0.0, 1.0) / (1.0 + h * 3.0);
        }
    }
    drawFighter(col, w, f[1], 1);
    drawFighter(col, w, f[0], 0);

    // The spark of the last hit.
    float since = iTime - m.hitAt;
    if (since < 0.25) {
        vec2 q = w - m.hitPos;
        float a = atan(q.y, q.x);
        float size = (0.04 + 0.025 * m.hitPower) * (1.0 + since * 3.0);
        float star = length(q) - size * (0.55 + 0.45 * pow(abs(cos(a * 3.0 + m.hitAt * 7.0)), 6.0));
        putAlpha(col, star, mix(vec3(1.0, 0.95, 0.6), vec3(1.0), 0.5), 1.0 - since / 0.25);
    }
    // A KO blasts a beam of light back across the screen.
    float koSince = iTime - m.koAt;
    if (koSince < 0.9) {
        vec2 dir = normalize(-m.koPos);
        vec2 q = w - m.koPos;
        float along = dot(q, dir);
        float side = abs(q.x * dir.y - q.y * dir.x);
        float beam = smoothstep(0.03 + along * 0.25, 0.0, side) * step(0.0, along) * exp(-along * 0.6);
        vec3 tint = m.koWho < 0.5 ? vec3(0.55, 0.7, 1.0) : vec3(1.0, 0.7, 0.4);
        col += beam * mix(vec3(1.0), tint, 0.5) * (1.0 - koSince / 0.9) * 1.6;
    }

    // The damage of each fighter, and its stocks, at the bottom.
    for (int i = 0; i < 2; i++) {
        vec2 c = vec2(i == 0 ? -0.42 : 0.42, -0.84);
        vec2 p = screen - c;
        float hpx = 2.0 / iResolution.y;
        float card = box(p, vec2(0.2, 0.085), 0.03);
        col *= 1.0 - 0.25 * clamp(0.5 - (card - 0.01) / (hpx * 4.0), 0.0, 1.0);
        vec3 cardColor = mix(vec3(0.99, 0.97, 0.93), vec3(0.16, 0.15, 0.17), dark);
        col = mix(col, cardColor, clamp(0.5 - card / hpx, 0.0, 1.0) * 0.92);

        // A portrait, from the same drawing as the fighter.
        vec2 face = p - vec2(-0.135, 0.0);
        float ring = length(face) - 0.062;
        col = mix(col, i == 0 ? vec3(0.62, 0.78, 0.92) : vec3(0.98, 0.84, 0.62), clamp(0.5 - ring / hpx, 0.0, 1.0));
        if (ring < 0.0) {
            vec3 pc = col;
            float save = px;
            px = hpx * 0.75;
            Fighter still = f[i];
            still.attack = 0.0;
            still.stun = f[i].stocks <= 0.0 ? 1.0 : 0.0;
            vec2 q = face * 0.75 + vec2(0.01, 0.125);
            if (i == 0) fisherman(pc, q, still, true); else cat(pc, q, still, true);
            px = save;
            col = pc;
        }

        // The damage: white at 0%, then yellow, orange, and red.
        float dmg = f[i].damage;
        vec3 hot = mix(mix(vec3(0.97), vec3(1.0, 0.82, 0.25), smoothstep(0.0, 60.0, dmg)),
                       vec3(0.85, 0.15, 0.1), smoothstep(60.0, 140.0, dmg));
        vec3 ink = mix(INK, vec3(0.95), dark);
        vec3 shown = mix(ink, hot * mix(0.75, 1.0, dark), smoothstep(0.0, 20.0, dmg));
        float pop = 1.0 + 0.25 * exp(-(iTime - f[i].hitAt) * 10.0);
        float digits = number(p, vec2(0.105, 0.01), 0.075 * pop, int(dmg + 0.5));
        float percent = min(length(p - vec2(0.13, 0.03)) - 0.007, length(p - vec2(0.155, -0.01)) - 0.007);
        percent = min(percent, seg(p, vec2(0.125, -0.015), vec2(0.16, 0.035)) - 0.003);
        if (f[i].stocks > 0.0) {
            col = mix(col, shown, clamp(0.5 - digits / hpx, 0.0, 1.0));
            col = mix(col, shown, clamp(0.5 - percent / hpx, 0.0, 1.0));
        }
        for (int s = 0; s < 3; s++) {
            float dotd = length(p - vec2(-0.03 + float(s) * 0.032, -0.058)) - 0.01;
            vec3 dotc = float(s) < f[i].stocks ? (i == 0 ? mix(NAVY * 1.6, vec3(0.5, 0.65, 0.95), dark) : FUR) : mix(vec3(0.82), vec3(0.3), dark);
            col = mix(col, dotc, clamp(0.5 - dotd / hpx, 0.0, 1.0));
        }
        float label = tag(p, vec2(-0.075, 0.065), 0.032, i, isCpu(f[i]));
        col = mix(col, i == 0 ? AEGEAN * 1.2 : FUR_DARK, clamp(0.5 - label / hpx, 0.0, 1.0));
    }

    // The winner, in a laurel wreath.
    if (m.over > 0.5) {
        int win = int(m.winner + 0.5);
        float show = smoothstep(0.6, 1.0, m.since) * (1.0 - smoothstep(4.6, 5.0, m.since));
        vec2 p = screen - vec2(0.0, 0.42);
        float hpx = 2.0 / iResolution.y;
        col = mix(col, col * 0.6, show * 0.5);
        float disc = length(p) - 0.2;
        col = mix(col, win == 0 ? vec3(0.62, 0.78, 0.92) : vec3(0.98, 0.84, 0.62), clamp(0.5 - disc / hpx, 0.0, 1.0) * show);
        if (disc < 0.0 && show > 0.0) {
            vec3 pc = col;
            float save = px;
            px = hpx * 0.5;
            Fighter still = f[win];
            still.attack = 0.0;
            still.stun = 0.0;
            vec2 q = p * 0.5 + vec2(0.012, 0.12);
            if (win == 0) fisherman(pc, q, still, true); else cat(pc, q, still, true);
            px = save;
            col = mix(col, pc, show);
        }
        for (int k = 0; k < 18; k++) {
            float side = k < 9 ? -1.0 : 1.0;
            float t = float(k - (k < 9 ? 0 : 9)) / 8.0;
            float a = mix(-1.2, 1.25, t);
            vec2 at = vec2(side * 0.26 * cos(a), 0.26 * sin(a));
            vec2 lq = rot(p - at, -(a + side * 0.6) * side);
            float leaf = ellipse(lq, vec2(0.03, 0.012));
            col = mix(col, mix(vec3(0.42, 0.55, 0.25), vec3(0.75, 0.62, 0.25), 0.4), clamp(0.5 - leaf / hpx, 0.0, 1.0) * show);
        }
        float label = tag(p, vec2(-0.07, -0.3), 0.06, win, isCpu(f[win]));
        col = mix(col, vec3(1.0, 0.95, 0.85), clamp(0.5 - label / hpx, 0.0, 1.0) * show);
    }

    col += (hash2(fragCoord + fract(iTime)) - 0.5) / 255.0;
    fragColor = vec4(col, 1.0);
}
