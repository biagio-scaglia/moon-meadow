shader_type spatial;
// Come psx_character, ma per modelli esterni (animali, decorazioni): accetta anche un colore pieno
// al posto della texture, e scarta le facce posteriori.
render_mode diffuse_lambert, specular_disabled, cull_back;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable, hint_default_white;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec3 glow = vec3(0.0);
uniform vec2 psx_res = vec2(213.0, 120.0);
uniform float alpha_cut = 0.0;   // > 0 per foglie ritagliate (cespugli): sotto questa alfa il pixel sparisce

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
	if (tex.a < alpha_cut) {
		discard;
	}
	ALBEDO = tex.rgb * albedo_color.rgb * COLOR.rgb;
	EMISSION = glow;
	ROUGHNESS = 0.95;
}
