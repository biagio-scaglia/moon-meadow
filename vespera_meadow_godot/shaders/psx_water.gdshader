shader_type spatial;
render_mode blend_mix, diffuse_lambert, specular_disabled, cull_back;

uniform sampler2D water_tex : source_color, filter_nearest, repeat_enable;
uniform vec4 shallow_color : source_color = vec4(0.14, 0.34, 0.38, 0.72);
uniform vec4 deep_color : source_color = vec4(0.04, 0.12, 0.22, 0.92);
uniform vec2 psx_res = vec2(213.0, 120.0);

varying vec3 world_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float wave = sin(TIME * 1.3 + wp.x * 0.7 + wp.z * 0.6) * 0.018 + cos(TIME * 0.9 - wp.z * 0.9) * 0.012;
	VERTEX.y += wave;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	vec4 snapped = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (abs(snapped.w) > 0.0001) {
		snapped.xyz /= snapped.w;
		snapped.xy = floor(psx_res * snapped.xy + 0.5) / psx_res;
		snapped.xyz *= snapped.w;
	}
	POSITION = snapped;
}

void fragment() {
	vec2 uv1 = UV * 7.0 + vec2(TIME * 0.022, TIME * 0.014);
	vec2 uv2 = UV * 5.0 - vec2(TIME * 0.016, -TIME * 0.012);
	vec3 t1 = texture(water_tex, uv1).rgb;
	vec3 t2 = texture(water_tex, uv2).rgb;
	float ripple = (t1.g + t2.g) * 0.5;

	// Radial depth from center of the lake UV (0.5, 0.5)
	float r = clamp(length(UV - vec2(0.5)) * 2.15, 0.0, 1.0);
	float depth_f = smoothstep(0.95, 0.15, r);

	// Subtle horizontal moon-glint streaks broken by ripple texture
	float streak = sin(world_pos.z * 3.4 + TIME * 1.4 + t1.r * 4.0) * 0.5 + 0.5;
	float glint = smoothstep(0.76, 0.96, streak * ripple) * depth_f;

	vec3 base_col = mix(shallow_color.rgb, deep_color.rgb, depth_f);
	base_col += (ripple - 0.5) * 0.07;
	ALBEDO = base_col + vec3(0.55, 0.68, 0.78) * glint * 0.42;
	ALPHA = mix(shallow_color.a, deep_color.a, depth_f);
	ROUGHNESS = 0.22;
}
