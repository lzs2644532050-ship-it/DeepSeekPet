shader_type spatial;
render_mode ambient_light_disabled, specular_schlick_ggx;

uniform sampler2D base_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 gain = vec3(1.0);
uniform vec3 shadow_tint : source_color = vec3(0.77, 0.79, 0.97);
uniform float shadow_amount : hint_range(0.0, 1.0) = 0.78;
uniform float soft_edge : hint_range(0.01, 0.35) = 0.105;
uniform float retained_tone : hint_range(0.0, 1.0) = 0.46;
uniform float highlight : hint_range(0.0, 0.3) = 0.018;
uniform float edge_glow : hint_range(0.0, 0.25) = 0.025;
uniform bool face = false;
uniform bool hair = false;
uniform float face_shadow : hint_range(0.0, 1.0) = 0.36;

void fragment() {
    // P6 stores linear contact tones divided by 1.24 on cloth and hair.
    vec3 contact = mix(vec3(0.80), COLOR.rgb, retained_tone);
    ALBEDO = texture(base_map, UV).rgb * gain * contact;
    ROUGHNESS = 1.0;
    SPECULAR = 0.0;
    // Broad fill preserves local colour when the key is fully occluded.
    vec3 cold = mix(vec3(1.0), shadow_tint, shadow_amount);
    vec3 shade = face ? mix(vec3(1.0), vec3(0.88,0.65,0.78),face_shadow) : cold;
    EMISSION = ALBEDO * shade * 0.86;
}

void light() {
    // One fixed directional key. Both the band boundaries and the contact
    // shadow respond to real light direction and the live shadow map.
    float d = dot(NORMAL, LIGHT);
    float wrap = face ? 0.17 : 0.0;
    float fade = max(soft_edge, 0.7 * fwidth(d));
    float low = smoothstep(0.03-fade, 0.03+fade, d+wrap);
    float high = smoothstep(0.58-fade, 0.58+fade, d+wrap);
    float level = mix(0.56*low + 0.44*high, high, face ? 0.34 : 0.0);
    float visibility = smoothstep(0.35, 1.0, ATTENUATION);
    float lit = level * mix(face ? 0.22 : 0.15, 1.0, visibility);
    vec3 power = LIGHT_COLOR / (PI * 0.65);
    vec3 cold = mix(vec3(1.0), shadow_tint, shadow_amount);
    vec3 shade = face ? mix(vec3(1.0), vec3(0.88,0.65,0.78),face_shadow) : cold;
    DIFFUSE_LIGHT += power * (vec3(1.095,1.06,1.055) - shade * 0.86) * lit;
    float silhouette = 1.0 - smoothstep(0.04, 0.40, dot(NORMAL,VIEW));
    vec3 half_vector = normalize(LIGHT + VIEW);
    float spec = max(0.0,dot(half_vector,NORMAL));
    float shine = smoothstep(0.945, 0.992, spec);
    if (hair) {
        // Flatten the highlight along the curve of each lock.
        float stripe = abs(dot(half_vector - NORMAL,vec3(0.0,1.0,0.0)));
        shine = smoothstep(0.76,0.98,spec) * (1.0-smoothstep(0.034,0.125,stripe));
    }
    SPECULAR_LIGHT += power * (vec3(0.68,0.79,1.0)*edge_glow*silhouette*(0.24+0.76*low)
        + vec3(0.78,0.86,1.0)*highlight*shine) * visibility;
}
