shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform float wind_speed = 1.85;
uniform float wind_strength = 0.13;
uniform vec3 player_pos = vec3(0.0, 0.0, 0.0);
uniform vec2 psx_res = vec2(213.0, 120.0);
uniform vec3 tip_color = vec3(0.58, 0.86, 0.72);   // le punte: salvia lunare nella radura, oro nel bosco d'autunno

varying float v_tip;

void vertex() {
	float h = clamp(VERTEX.y * 2.4, 0.0, 1.0);
	v_tip = h;
	vec3 world_pos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;

	// Rolling breeze gusts + subtle high-frequency flutter
	float gust = sin(TIME * wind_speed * 0.65 + world_pos.x * 0.24 + world_pos.z * 0.18);
	float flutter = sin(TIME * wind_speed * 1.9 + world_pos.x * 1.15 - world_pos.z * 0.95) * 0.35;
	float sway = (gust + flutter) * wind_strength * h * h;

	VERTEX.x += sway;
	VERTEX.z += sway * 0.45;

	// Gentle parting around Lady Vespera's feet/dress as she explores
	vec2 to_blade = world_pos.xz - player_pos.xz;
	float dist = length(to_blade);
	float dy = abs(world_pos.y - player_pos.y);
	if (dist < 0.85 && dist > 0.001 && dy < 1.2) {
		float push = (1.0 - smoothstep(0.18, 0.85, dist)) * 0.28 * h;
		// direzione dal mondo allo spazio del ciuffo (ogni ciuffo è ruotato)
		vec2 dir = normalize((vec4(to_blade.x, 0.0, to_blade.y, 0.0) * MODEL_MATRIX).xz);
		VERTEX.x += dir.x * push;
		VERTEX.z += dir.y * push;
		VERTEX.y -= push * 0.35;
	}

	vec4 snapped = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (abs(snapped.w) > 0.0001) {
		snapped.xyz /= snapped.w;
		snapped.xy = floor(psx_res * snapped.xy + 0.5) / psx_res;
		snapped.xyz *= snapped.w;
	}
	POSITION = snapped;
}

void fragment() {
	// Dark mossy base -> lush emerald -> subtle moonlit sage tips
	vec3 base_col = COLOR.rgb * mix(0.48, 1.15, v_tip);
	ALBEDO = mix(base_col, tip_color, pow(v_tip, 2.2) * 0.22);
	ROUGHNESS = 0.92;
}
