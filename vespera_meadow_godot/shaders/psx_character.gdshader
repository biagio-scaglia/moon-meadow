shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform bool use_alpha_scissor = false;
uniform float alpha_scissor = 0.5;
uniform vec2 psx_res = vec2(213.0, 120.0);

void vertex() {
	vec4 snapped = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (abs(snapped.w) > 0.0001) {
		snapped.xyz /= snapped.w;
		snapped.xy = floor(psx_res * snapped.xy + 0.5) / psx_res;
		snapped.xyz *= snapped.w;
	}
	POSITION = snapped;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	if (use_alpha_scissor && tex.a < alpha_scissor) {
		discard;
	}
	ALBEDO = tex.rgb * COLOR.rgb;
	ROUGHNESS = 0.95;
}
