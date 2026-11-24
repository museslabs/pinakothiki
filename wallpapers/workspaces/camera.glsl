// The view. x = the workspace that it shows, y = its speed.
//
// The view follows the workspace on a critically damped spring: it starts
// fast and settles without going past. At the start it jumps to the
// workspace, so the wallpaper does not pan in from workspace 1.

// A brisk spring: a move to the next workspace takes about half a second,
// and still eases in and out.
const float STIFFNESS = 8.5;
// Workspaces each second, at most. A jump from 1 to 9 stays readable.
const float MAX_SPEED = 9.0;

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    vec4 cam = texelFetch(iChannel0, ivec2(0), 0);
    float target = workspaceTarget();
    // The command runs for the first time a moment after the start.
    if (iFrame == 0 || iTime < 1.0) {
        fragColor = vec4(target, 0.0, 0.0, 0.0);
        return;
    }
    float dt = clamp(iTimeDelta, 0.0, 0.05);
    float pull = STIFFNESS * STIFFNESS * (target - cam.x) - 2.0 * STIFFNESS * cam.y;
    float speed = clamp(cam.y + pull * dt, -MAX_SPEED, MAX_SPEED);
    fragColor = vec4(cam.x + speed * dt, speed, 0.0, 0.0);
}
