shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 gain = vec3(1.0);
uniform float brightness : hint_range(0.5,1.8) = 1.0;
uniform float glint : hint_range(0.0,2.0) = 1.0;
uniform bool iris = false;
uniform bool catchlight = false;

void fragment() {
    vec3 c = texture(base_map,UV).rgb * gain * COLOR.rgb;
    // Keep the iris gradient, pupil and painted glints on the actual lid meshes.
    float edge = 1.0-smoothstep(0.1,0.8,dot(normalize(NORMAL),VIEW));
    c *= brightness * (iris ? 1.0-0.14*edge : 1.0);
    ALBEDO = catchlight ? c * glint : c;
}
