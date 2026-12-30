shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform float pixels : hint_range(0.0, 3.0) = 0.9;
uniform vec3 ink : source_color = vec3(0.19,0.17,0.38);

void vertex() {
    // Extrude only in the image plane. Bias behind the surface to avoid
    // drawing a seam on every intersecting lock, tassel or fold.
    vec3 n = MODELVIEW_NORMAL_MATRIX * NORMAL;
    vec3 p = (MODELVIEW_MATRIX * vec4(VERTEX,1.0)).xyz;
    p.z -= 0.004;
    vec2 scale = abs(vec2(PROJECTION_MATRIX[0][0],PROJECTION_MATRIX[1][1]));
    p.xy += normalize(n).xy * (2.0 * pixels / (VIEWPORT_SIZE * scale));
    POSITION = PROJECTION_MATRIX * vec4(p,1.0);
}

void fragment() {
    ALBEDO = ink;
}
