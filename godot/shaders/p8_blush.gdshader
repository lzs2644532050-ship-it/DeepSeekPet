shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
uniform float strength : hint_range(0.0,1.0) = 0.0;

void fragment() {
    // CheekVolume's two cheek centres in the P6 Face atlas. The overlay
    // follows the same triangles as the underlying skin through every pose.
    vec2 q = vec2(abs(UV.x - 0.43099) - 0.07091, UV.y - 0.210);
    q.x -= 0.19 * q.y;
    q /= vec2(0.044,0.034);
    ALBEDO = vec3(1.0,0.17,0.19);
    ALPHA = strength * exp(-1.5 * dot(q,q));
}
