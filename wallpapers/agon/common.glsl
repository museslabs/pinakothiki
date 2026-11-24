// Agon: the shared code. The stage, the attacks, and the layout of the game
// buffer.
//
// The world: y goes up, the screen is 2 units tall, and x = 0 is its middle.
// A fighter's position is the point between its feet.
//
// The game buffer is 6 texels wide and 3 high. Row 0 is the fisherman, row 1
// the cat, and row 2 the match. A fighter's texels:
//   0: position, speed
//   1: facing (1 = right), on the ground, jumps left, time left to drop
//      through a platform
//   2: damage (percent), stocks left, time left in hitstun, time left
//      invincible
//   3: attack (see below), time into it, 1 if it landed, 1 if the rising
//      jump was used in this jump
//   4: seconds since its player last pressed a key, the walk cycle, time
//      left before it comes back after a KO, when it last landed
//   5: its spin while it flies, speed of the spin, when it was last hit,
//      time left floating after it came back
// The match's texels:
//   0: 1 when someone won, seconds since, who won, time left in hitlag
//   1: where the last hit landed, when, how hard
//   2: where the last KO was, when, who
//   3: the round

const float PI = 3.14159265;

// ---- the stage ------------------------------------------------------------

const float STAGE_TOP = -0.42;
const float STAGE_BOTTOM = -0.6;
const float STAGE_EDGE = 0.8;
// The platforms that you can jump up through: x from, x to, and the top.
const vec3 PLATFORM[3] = vec3[3](vec3(-0.63, -0.27, -0.06), vec3(0.27, 0.63, -0.06), vec3(-0.19, 0.19, 0.3));
// Past these, a fighter is out: left, right, bottom, top.
const vec4 BLAST = vec4(-1.72, 1.72, -1.3, 1.55);
const float STOCKS = 3.0;
const vec2 HURT = vec2(0.0, 0.085);
const float HURT_RADIUS = 0.07;

// ---- attacks ----------------------------------------------------------------

const float JAB = 1.0;
const float UPPER = 2.0;
const float SPIKE = 3.0;
const float SWEEP = 4.0;
const float SPECIAL = 5.0;
const float RISE = 6.0;

struct Attack {
    // The hitbox, from the feet, with x toward where the fighter faces, and
    // its radius.
    vec3 box;
    // When the hitbox is out, and how long the attack lasts, in seconds.
    vec2 window;
    float total;
    // Damage in percent, knockback at 0%, knockback for each percent, and
    // the angle of the launch, from straight ahead, in degrees.
    vec4 power;
};

Attack attackOf(float kind) {
    if (kind == UPPER) return Attack(vec3(0.02, 0.2, 0.08), vec2(0.07, 0.18), 0.32, vec4(8.0, 1.1, 0.026, 86.0));
    if (kind == SPIKE) return Attack(vec3(0.0, -0.01, 0.075), vec2(0.1, 0.22), 0.38, vec4(10.0, 0.8, 0.02, -72.0));
    if (kind == SWEEP) return Attack(vec3(0.1, 0.03, 0.08), vec2(0.07, 0.17), 0.3, vec4(8.0, 1.0, 0.022, 22.0));
    if (kind == SPECIAL) return Attack(vec3(0.14, 0.09, 0.09), vec2(0.22, 0.32), 0.55, vec4(15.0, 1.5, 0.033, 40.0));
    if (kind == RISE) return Attack(vec3(0.0, 0.1, 0.1), vec2(0.0, 0.3), 0.45, vec4(6.0, 1.1, 0.012, 80.0));
    return Attack(vec3(0.11, 0.09, 0.07), vec2(0.06, 0.16), 0.28, vec4(7.0, 0.9, 0.022, 35.0));
}

// ---- the game buffer ----------------------------------------------------------

struct Fighter {
    vec2 pos;
    vec2 vel;
    float facing;
    float grounded;
    float jumps;
    float drop;
    float damage;
    float stocks;
    float stun;
    float safe;
    float attack;
    float attackTime;
    float hit;
    float risen;
    float idle;
    float walk;
    float respawn;
    float landedAt;
    float spin;
    float spinSpeed;
    float hitAt;
    float hover;
};

struct Match {
    float over;
    float since;
    float winner;
    float freeze;
    vec2 hitPos;
    float hitAt;
    float hitPower;
    vec2 koPos;
    float koAt;
    float koWho;
    float round;
};

vec4 cell(sampler2D s, int x, int y) {
    return texelFetch(s, ivec2(x, y), 0);
}

Fighter loadFighter(sampler2D s, int row) {
    vec4 a = cell(s, 0, row);
    vec4 b = cell(s, 1, row);
    vec4 c = cell(s, 2, row);
    vec4 d = cell(s, 3, row);
    vec4 e = cell(s, 4, row);
    vec4 f = cell(s, 5, row);
    return Fighter(a.xy, a.zw, b.x, b.y, b.z, b.w, c.x, c.y, c.z, c.w, d.x, d.y, d.z, d.w,
                   e.x, e.y, e.z, e.w, f.x, f.y, f.z, f.w);
}

vec4 fighterTexel(Fighter f, int x) {
    if (x == 0) return vec4(f.pos, f.vel);
    if (x == 1) return vec4(f.facing, f.grounded, f.jumps, f.drop);
    if (x == 2) return vec4(f.damage, f.stocks, f.stun, f.safe);
    if (x == 3) return vec4(f.attack, f.attackTime, f.hit, f.risen);
    if (x == 4) return vec4(f.idle, f.walk, f.respawn, f.landedAt);
    return vec4(f.spin, f.spinSpeed, f.hitAt, f.hover);
}

Match loadMatch(sampler2D s) {
    vec4 a = cell(s, 0, 2);
    vec4 b = cell(s, 1, 2);
    vec4 c = cell(s, 2, 2);
    vec4 d = cell(s, 3, 2);
    return Match(a.x, a.y, a.z, a.w, b.xy, b.z, b.w, c.xy, c.z, c.w, d.x);
}

vec4 matchTexel(Match m, int x) {
    if (x == 0) return vec4(m.over, m.since, m.winner, m.freeze);
    if (x == 1) return vec4(m.hitPos, m.hitAt, m.hitPower);
    if (x == 2) return vec4(m.koPos, m.koAt, m.koWho);
    return vec4(m.round, 0.0, 0.0, 0.0);
}

// The computer plays a fighter whose player has not pressed a key for this
// long.
const float IDLE_TO_CPU = 8.0;

bool isCpu(Fighter f) {
    return f.idle > IDLE_TO_CPU;
}

float hash1(float n) {
    return fract(sin(n * 127.1) * 43758.5453);
}
