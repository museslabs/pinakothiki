// Workspaces: the shared code.
//
// iChannel0 = the camera (camera.glsl). x = the workspace that the view
// shows, eased, where 1 is the first. y = its speed.
//
// Positions are in screen heights: the screen is 1 unit tall, and its width
// is its aspect ratio. The nearest layer moves one screen width for each
// workspace.

// Set an hour (0 to 24) to preview its light, for example with `phonto
// dump`. -1 follows the clock and the sun at your [location].
#define HOUR -1.0

const float PI = 3.14159265;

float hash1(float n) {
    return fract(sin(n * 127.1) * 43758.5453);
}

float hash2(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise1(float x) {
    float i = floor(x);
    float f = fract(x);
    return mix(hash1(i), hash1(i + 1.0), f * f * (3.0 - 2.0 * f));
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), u.x),
               mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm1(float x) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) {
        v += a * noise1(x);
        x = x * 2.03 + 17.0;
        a *= 0.5;
    }
    return v;
}

// The workspace that the command gives. A special workspace, such as the
// scratchpad of Hyprland, has a number below 1, and the view stays at 1.
float workspaceTarget() {
    return clamp(floor(iInput.workspace + 0.5), 1.0, 99.0);
}

float localSeconds() {
    // float() lets HOUR be written as 9 as well as 9.0.
    float hour = float(HOUR);
    return hour >= 0.0 ? mod(hour, 24.0) * 3600.0 : iDate.w;
}

// The sun at this moment, from iDate and iLocation. x is its elevation
// above the horizon, and y is its azimuth from north to the east, in degrees.
// The formulas are the NOAA approximations, as in the koi pond.
vec2 sun() {
    const int DAYS_BEFORE[12] = int[12](0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334);
    int year = int(iDate.x);
    int month = int(iDate.y);
    bool leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0;
    float day = float(DAYS_BEFORE[month] + int(iDate.z) - 1 + (leap && month > 1 ? 1 : 0));
    float lat = radians(iLocation.x);
    float lon = iLocation.y;
    float zone = iLocation.z * 60.0;
    float seconds = localSeconds();

    float g = 2.0 * PI / 365.0 * (day + (seconds / 3600.0 - 12.0) / 24.0);
    float equation = 229.18 * (0.000075 + 0.001868 * cos(g) - 0.032077 * sin(g)
        - 0.014615 * cos(2.0 * g) - 0.040849 * sin(2.0 * g));
    float declination = 0.006918 - 0.399912 * cos(g) + 0.070257 * sin(g)
        - 0.006758 * cos(2.0 * g) + 0.000907 * sin(2.0 * g)
        - 0.002697 * cos(3.0 * g) + 0.00148 * sin(3.0 * g);
    float solar = seconds / 60.0 + equation + 4.0 * lon - zone;
    float hourAngle = radians(solar / 4.0 - 180.0);
    float cosZenith = clamp(sin(lat) * sin(declination)
        + cos(lat) * cos(declination) * cos(hourAngle), -1.0, 1.0);
    float elevation = 90.0 - degrees(acos(cosZenith));
    float azimuth = degrees(atan(sin(hourAngle),
        cos(hourAngle) * sin(lat) - tan(declination) * cos(lat))) + 180.0;
    return vec2(elevation, azimuth);
}
