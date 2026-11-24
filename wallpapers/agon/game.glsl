// The match, one frame at a time. Every texel works out the whole frame,
// both fighters and the match, and keeps its own part (see common.glsl).
// iChannel0 = this buffer, iChannel1 = the keyboard.

const float GRAVITY = 4.6;
const float JUMP = 2.05;
const float DOUBLE_JUMP = 1.85;
const float RISE_JUMP = 2.75;
const float RUN = 1.05;
const float AIR = 0.85;
const float FALL = 2.1;
const float FAST_FALL = 3.1;

// ---- input --------------------------------------------------------------------

struct Pad {
    float left;
    float right;
    float up;
    float down;
    float jump;
    float drop;
    float attack;
    float special;
    float any;
};

float held(int code) {
    return texelFetch(iChannel1, ivec2(code, 0), 0).x;
}

float pressed(int code) {
    return texelFetch(iChannel1, ivec2(code, 1), 0).x;
}

// The keys, as JavaScript key codes, by their place on a US keyboard.
Pad keys(int who) {
    Pad p;
    if (who == 0) {
        p.left = held(65);
        p.right = held(68);
        p.up = held(87);
        p.down = held(83);
        p.jump = max(pressed(87), pressed(32));
        p.drop = pressed(83);
        p.attack = pressed(70);
        p.special = pressed(71);
        p.any = max(max(max(p.left, p.right), max(p.up, p.down)), max(max(held(32), held(70)), held(71)));
    } else {
        p.left = held(37);
        p.right = held(39);
        p.up = held(38);
        p.down = held(40);
        p.jump = pressed(38);
        p.drop = pressed(40);
        p.attack = max(pressed(75), pressed(190));
        p.special = max(pressed(76), pressed(191));
        p.any = max(max(max(p.left, p.right), max(p.up, p.down)),
                    max(max(held(75), held(190)), max(held(76), held(191))));
    }
    return p;
}

Pad nothing() {
    return Pad(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
}

bool offStage(Fighter f) {
    return abs(f.pos.x) > STAGE_EDGE + 0.02 || f.pos.y < STAGE_TOP - 0.04;
}

// The computer: it gets back to the stage, walks up to the other fighter,
// and hits it. Its mind changes six times a second, so it hesitates now and
// then, and you can beat it.
Pad cpu(Fighter f, Fighter o, int who) {
    Pad p = nothing();
    float beat = floor(iTime * 6.0);
    float r1 = hash1(beat * 1.7 + float(who) * 31.0);
    float r2 = hash1(beat * 3.1 + float(who) * 17.0 + 5.0);

    if (offStage(f)) {
        if (f.pos.x > 0.0) p.left = 1.0; else p.right = 1.0;
        if (f.vel.y < 0.3 && f.pos.y < STAGE_TOP + 0.2) {
            if (f.jumps > 0.5) {
                p.jump = 1.0;
            } else if (f.risen < 0.5 && f.attack == 0.0) {
                p.up = 1.0;
                p.special = 1.0;
            }
        }
        return p;
    }
    if (o.respawn > 0.0 || o.stocks <= 0.0 || o.hover > 0.0) {
        // Nobody to fight: drift back toward the middle.
        if (abs(f.pos.x) > 0.3 && r1 > 0.5) {
            if (f.pos.x > 0.0) p.left = 1.0; else p.right = 1.0;
        }
        return p;
    }

    vec2 d = o.pos - f.pos;
    float aim = clamp(o.pos.x - sign(d.x) * 0.1, -STAGE_EDGE + 0.12, STAGE_EDGE - 0.12);
    if (abs(aim - f.pos.x) > 0.04 && r1 > 0.12) {
        if (aim < f.pos.x) p.left = 1.0; else p.right = 1.0;
    }
    if (d.y > 0.18 && abs(d.x) < 0.35 && r2 > 0.55 && f.vel.y <= 0.0) {
        p.jump = 1.0;
    }
    if (d.y < -0.2 && f.grounded > 0.5 && f.pos.y > STAGE_TOP + 0.1 && abs(d.x) < 0.4 && r2 > 0.7) {
        p.down = 1.0;
        p.drop = 1.0;
    }
    if (f.attack == 0.0 && o.safe <= 0.0 && r1 > 0.3) {
        bool close = abs(d.x) < 0.2 && abs(d.y) < 0.15;
        if (close && d.x * f.facing > -0.02) {
            if (o.damage > 70.0 && r2 > 0.45) p.special = 1.0; else p.attack = 1.0;
        } else if (d.y > 0.1 && d.y < 0.3 && abs(d.x) < 0.12) {
            p.up = 1.0;
            p.attack = 1.0;
        } else if (d.y < -0.08 && abs(d.x) < 0.1 && f.grounded < 0.5) {
            p.down = 1.0;
            p.attack = 1.0;
        }
    }
    return p;
}

// ---- moving ------------------------------------------------------------------

float approach(float v, float target, float step_) {
    return v + clamp(target - v, -step_, step_);
}

void respawn(inout Fighter f, int who) {
    f.pos = vec2(who == 0 ? -0.35 : 0.35, 0.75);
    f.vel = vec2(0.0);
    f.facing = who == 0 ? 1.0 : -1.0;
    f.grounded = 0.0;
    f.jumps = 1.0;
    f.damage = 0.0;
    f.stun = 0.0;
    f.safe = 2.0;
    f.attack = 0.0;
    f.risen = 0.0;
    f.spin = 0.0;
    f.spinSpeed = 0.0;
    f.hover = 1.5;
}

void move(inout Fighter f, Pad pad, float dt) {
    f.drop = max(f.drop - dt, 0.0);
    f.safe = max(f.safe - dt, 0.0);

    // After a KO, it floats above the stage until it moves, or for a while.
    if (f.hover > 0.0) {
        f.hover -= dt;
        if (pad.left + pad.right + pad.jump + pad.attack + pad.special + pad.down > 0.0) {
            f.hover = 0.0;
        }
        if (f.hover > 0.0) {
            return;
        }
    }

    if (f.stun > 0.0) {
        // Flying: no control, drag, and gravity.
        f.stun -= dt;
        f.vel *= exp(-1.3 * dt);
        f.vel.y -= GRAVITY * dt;
        f.spin += f.spinSpeed * dt;
        f.attack = 0.0;
    } else {
        // Upright again, the short way round.
        f.spin = mix(mod(f.spin + PI, 2.0 * PI) - PI, 0.0, 1.0 - exp(-dt * 12.0));
        float dir = pad.right - pad.left;
        Attack a = attackOf(f.attack);
        bool rooted = f.attack > 0.0 && f.grounded > 0.5;
        if (dir != 0.0 && f.attack == 0.0) {
            f.facing = sign(dir);
        }
        float target = rooted ? 0.0 : dir * (f.grounded > 0.5 ? RUN : AIR);
        float accel = f.grounded > 0.5 ? (dir == 0.0 || rooted ? 8.0 : 9.0) : 4.5;
        f.vel.x = approach(f.vel.x, target, accel * dt);

        if (pad.jump > 0.5 && !rooted) {
            if (f.grounded > 0.5) {
                f.vel.y = JUMP;
                f.grounded = 0.0;
            } else if (f.jumps > 0.5) {
                f.vel.y = DOUBLE_JUMP;
                f.jumps -= 1.0;
            }
        }
        if (pad.drop > 0.5 && f.grounded > 0.5 && f.pos.y > STAGE_TOP + 0.01) {
            f.grounded = 0.0;
            f.drop = 0.25;
            f.pos.y -= 0.01;
        }

        if (f.attack == 0.0) {
            if (pad.attack > 0.5) {
                f.attack = pad.up > 0.5 ? UPPER : (pad.down > 0.5 ? (f.grounded > 0.5 ? SWEEP : SPIKE) : JAB);
            } else if (pad.special > 0.5) {
                if (pad.up > 0.5 && f.risen < 0.5) {
                    f.attack = RISE;
                    f.risen = 1.0;
                    f.vel.y = RISE_JUMP;
                    f.vel.x = f.facing * 0.35;
                    f.grounded = 0.0;
                } else if (pad.up < 0.5) {
                    f.attack = SPECIAL;
                }
            }
            f.attackTime = 0.0;
            f.hit = 0.0;
        } else {
            float before = f.attackTime;
            f.attackTime += dt;
            // The special lunges as it swings.
            if (f.attack == SPECIAL && before < a.window.x && f.attackTime >= a.window.x) {
                f.vel.x += f.facing * 0.7;
            }
            if (f.attackTime >= a.total) {
                f.attack = 0.0;
            }
        }

        if (f.grounded < 0.5) {
            float limit = pad.down > 0.5 && f.vel.y < 0.4 ? FAST_FALL : FALL;
            f.vel.y -= GRAVITY * (pad.down > 0.5 && f.vel.y < 0.4 ? 1.8 : 1.0) * dt;
            f.vel.y = max(f.vel.y, -limit);
        }
    }

    // Moving, then landing on the stage or a platform.
    float lastY = f.pos.y;
    f.pos += f.vel * dt;
    if (f.vel.y <= 0.0) {
        bool landed = false;
        float top = 0.0;
        if (lastY >= STAGE_TOP - 0.001 && f.pos.y <= STAGE_TOP && abs(f.pos.x) <= STAGE_EDGE + 0.02) {
            landed = true;
            top = STAGE_TOP;
        }
        for (int i = 0; i < 3; i++) {
            vec3 pl = PLATFORM[i];
            if (f.drop <= 0.0 && lastY >= pl.z - 0.001 && f.pos.y <= pl.z && f.pos.x >= pl.x - 0.02 && f.pos.x <= pl.y + 0.02) {
                landed = true;
                top = pl.z;
            }
        }
        if (landed) {
            if (f.grounded < 0.5) {
                f.landedAt = iTime;
                // Landing ends an attack in the air.
                if (f.attack != SWEEP && f.attack != JAB && f.attack != UPPER) {
                    f.attack = 0.0;
                }
                if (f.stun > 0.0) {
                    f.stun = min(f.stun, 0.08);
                }
            }
            f.pos.y = top;
            f.vel.y = 0.0;
            f.grounded = 1.0;
            f.jumps = 1.0;
            f.risen = 0.0;
        }
    }
    // Walked off an edge.
    if (f.grounded > 0.5) {
        bool under = abs(f.pos.y - STAGE_TOP) < 0.002 && abs(f.pos.x) <= STAGE_EDGE + 0.02;
        for (int i = 0; i < 3; i++) {
            vec3 pl = PLATFORM[i];
            under = under || (abs(f.pos.y - pl.z) < 0.002 && f.pos.x >= pl.x - 0.02 && f.pos.x <= pl.y + 0.02);
        }
        if (!under) {
            f.grounded = 0.0;
        }
        f.walk = mod(f.walk + abs(f.vel.x) * dt * 16.0, 200.0 * PI);
    }
    // The sides and the bottom of the stage are solid.
    if (f.pos.y < STAGE_TOP - 0.005 && f.pos.y > STAGE_BOTTOM - 0.16 && abs(f.pos.x) < STAGE_EDGE + 0.03) {
        if (lastY + 0.17 <= STAGE_BOTTOM + 0.001 && f.vel.y > 0.0) {
            f.pos.y = STAGE_BOTTOM - 0.17;
            f.vel.y = 0.0;
        } else {
            f.pos.x = sign(f.pos.x) * (STAGE_EDGE + 0.03);
            f.vel.x = 0.0;
        }
    }
}

// `a` hits `b` if the hitbox of its attack is out and touches `b`.
void strike(inout Fighter a, inout Fighter b, inout Match m) {
    if (a.attack == 0.0 || a.hit > 0.5 || b.safe > 0.0 || b.respawn > 0.0 || b.hover > 0.0 || b.stocks <= 0.0) {
        return;
    }
    Attack k = attackOf(a.attack);
    if (a.attackTime < k.window.x || a.attackTime > k.window.y) {
        return;
    }
    vec2 box = a.pos + vec2(k.box.x * a.facing, k.box.y);
    vec2 body = b.pos + HURT;
    if (length(box - body) > k.box.z + HURT_RADIUS) {
        return;
    }
    a.hit = 1.0;
    b.damage = min(b.damage + k.power.x, 999.0);
    float knock = k.power.y + k.power.z * b.damage;
    float angle = radians(k.power.w);
    // A spike on someone standing pops them up instead.
    if (angle < 0.0 && b.grounded > 0.5) {
        angle = radians(25.0);
    }
    b.vel = knock * vec2(cos(angle) * a.facing, sin(angle));
    b.stun = 0.1 + knock * 0.1;
    b.grounded = 0.0;
    b.attack = 0.0;
    b.spinSpeed = a.facing * knock * 5.0;
    b.hitAt = iTime;
    m.freeze = 0.035 + k.power.x * 0.004;
    m.hitPos = mix(box, body, 0.5);
    m.hitAt = iTime;
    m.hitPower = knock;
}

// Past the edge of the screen: out, and back after a moment, or the end.
void blast(inout Fighter f, Fighter o, inout Match m, int who) {
    if (f.respawn > 0.0 || f.stocks <= 0.0) {
        return;
    }
    if (f.pos.x > BLAST.x && f.pos.x < BLAST.y && f.pos.y > BLAST.z && f.pos.y < BLAST.w) {
        return;
    }
    f.stocks -= 1.0;
    m.koPos = clamp(f.pos, BLAST.xz, BLAST.yw);
    m.koAt = iTime;
    m.koWho = float(who);
    f.respawn = 1.1;
    f.vel = vec2(0.0);
    if (f.stocks <= 0.0 && m.over < 0.5) {
        m.over = 1.0;
        m.since = 0.0;
        m.winner = float(1 - who);
    }
}

void newMatch(inout Fighter a, inout Fighter b, inout Match m) {
    respawn(a, 0);
    respawn(b, 1);
    a.pos = vec2(-0.45, STAGE_TOP);
    b.pos = vec2(0.45, STAGE_TOP);
    a.grounded = 1.0;
    b.grounded = 1.0;
    a.hover = 0.0;
    b.hover = 0.0;
    a.safe = 0.0;
    b.safe = 0.0;
    a.stocks = STOCKS;
    b.stocks = STOCKS;
    a.respawn = 0.0;
    b.respawn = 0.0;
    m.over = 0.0;
    m.since = 0.0;
    m.round += 1.0;
}

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    Fighter f[2];
    f[0] = loadFighter(iChannel0, 0);
    f[1] = loadFighter(iChannel0, 1);
    Match m = loadMatch(iChannel0);
    float dt = clamp(iTimeDelta, 0.0, 1.0 / 30.0);

    if (iFrame == 0) {
        m = Match(0.0, 0.0, 0.0, 0.0, vec2(0.0), -10.0, 0.0, vec2(0.0), -10.0, 0.0, 0.0);
        newMatch(f[0], f[1], m);
        // Nobody has pressed a key yet: the computer plays both.
        f[0].idle = 100.0;
        f[1].idle = 100.0;
        f[0].hitAt = -10.0;
        f[1].hitAt = -10.0;
    } else {
        Pad pads[2];
        for (int i = 0; i < 2; i++) {
            Pad k = keys(i);
            f[i].idle = k.any > 0.5 ? 0.0 : min(f[i].idle + dt, 100.0);
            // WebGL has no ?: for structs.
            if (isCpu(f[i])) {
                pads[i] = cpu(f[i], f[1 - i], i);
            } else {
                pads[i] = k;
            }
            if (m.over > 0.5) {
                pads[i] = nothing();
            }
        }

        if (m.freeze > 0.0) {
            // Hitlag: the moment of a hit holds still.
            m.freeze -= dt;
        } else {
            for (int i = 0; i < 2; i++) {
                if (f[i].respawn > 0.0) {
                    f[i].respawn -= dt;
                    if (f[i].respawn <= 0.0 && f[i].stocks > 0.0) {
                        respawn(f[i], i);
                    }
                    continue;
                }
                if (f[i].stocks <= 0.0) {
                    continue;
                }
                move(f[i], pads[i], dt);
            }
            strike(f[0], f[1], m);
            strike(f[1], f[0], m);
            blast(f[0], f[1], m, 0);
            blast(f[1], f[0], m, 1);
        }

        if (m.over > 0.5) {
            m.since += dt;
            if (m.since > 5.0) {
                newMatch(f[0], f[1], m);
            }
        }
    }

    int x = int(fragCoord.x);
    int y = int(fragCoord.y);
    fragColor = y < 2 ? fighterTexel(f[y], x) : matchTexel(m, x);
}
