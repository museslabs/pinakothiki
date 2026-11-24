// The page as it was before the last thing drawn, for undo. When a drag
// starts, or the page clears, this keeps the page of the last frame.
// iChannel0 = the page, iChannel1 = this buffer, iChannel2 = the state.

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
    ivec2 p = ivec2(fragCoord);
    vec4 kept = texelFetch(iChannel1, p, 0);
    if (iFrame == 0) {
        kept = vec4(0.0);
    } else if (state(iChannel2, 3).y > 0.5) {
        kept = texelFetch(iChannel0, p, 0);
    }
    fragColor = kept;
}
