shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 gain = vec3(1.0);
uniform float brightness : hint_range(0.5,1.8) = 1.0;
uniform float glint : hint_range(0.0,2.0) = 1.0;
uniform bool iris = false;
uniform bool catchlight = false;

// The two lids supply the opening only. Skin, blushing and shadowing all
// come from the same CheekVolume surface throughout the blink.
uniform sampler2D limits : filter_linear, repeat_disable;
uniform mat4 to_rest;
uniform vec2 span;
uniform vec4 weights;
uniform float worried;
varying vec2 on_face;

void vertex() {
    vec3 p = (to_rest * vec4(VERTEX, 1.0)).xyz;
    on_face = vec2(abs(p.x), p.y);
}

void fragment() {
    float u = (on_face.x - span.x) / span.y;
    vec4 base = texture(limits, vec2(u, 1.0 / 6.0));
    vec4 closed = texture(limits, vec2(u, 0.5));
    vec4 slant = texture(limits, vec2(u, 5.0 / 6.0));
    vec2 gap = base.xy + base.zw * weights.x + closed.xy * weights.y
        + closed.zw * weights.z + slant.xy * weights.w + slant.zw * worried;
    if (on_face.y > gap.x || on_face.y < gap.y || weights.y >= 0.99999) {
        discard;
    }
    vec3 c = texture(base_map,UV).rgb * gain * COLOR.rgb;
    // Keep the iris gradient, pupil and painted glints on the original curved meshes.
    float edge = 1.0-smoothstep(0.1,0.8,dot(normalize(NORMAL),VIEW));
    c *= brightness * (iris ? 1.0-0.14*edge : 1.0);
    ALBEDO = catchlight ? c * glint : c;
}
