shader_type spatial;
render_mode unshaded, cull_disabled, specular_disabled, shadows_disabled;
// Camera-space key + high fill. Painted coat shading stays intact.
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D map : source_color, filter_linear_mipmap;
uniform bool use_map = false;
uniform bool use_vertex_color = false;
uniform float alpha_test = 0.0;
void fragment() {
    vec4 tex = use_map ? texture(map, UV) : vec4(1.0);
    // Eye/face shells contain transparent areas over the entire coat mesh.
    // Keep their cutout; treating those texels as opaque makes a dark silhouette.
    if (tex.a * albedo.a < max(alpha_test, 0.5)) discard;
    vec3 base = tex.rgb * albedo.rgb;
    if (use_vertex_color) base *= COLOR.rgb;
    float key = dot(normalize(NORMAL), normalize(vec3(-0.45, 0.65, 0.8)));
    float band = key > 0.5 ? 1.06 : (key > -0.15 ? 0.97 : 0.87);
    vec3 ink = mix(base, sqrt(max(base, vec3(0.0))), 0.14);
    ALBEDO = clamp(ink * band * vec3(1.02, 1.0, 0.96), vec3(0.0), vec3(1.0));
}
