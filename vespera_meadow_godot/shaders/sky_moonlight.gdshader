shader_type sky;

uniform vec3 moon_dir = vec3(0.0, 0.24, -0.97);

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = clamp(dir.y * 0.5 + 0.5, 0.0, 1.0);

	vec3 zenith = vec3(0.032, 0.052, 0.130);
	vec3 mid = vec3(0.072, 0.142, 0.210);
	vec3 horiz = vec3(0.150, 0.310, 0.285);

	vec3 col = mix(horiz, mid, smoothstep(0.48, 0.64, h));
	col = mix(col, zenith, smoothstep(0.60, 0.92, h));

	// Soft moonlight atmospheric glow around the moon direction
	vec3 mdir = normalize(moon_dir);
	float mdot = max(dot(dir, mdir), 0.0);
	col += vec3(0.30, 0.42, 0.54) * pow(mdot, 7.0) * 0.72;
	col += vec3(0.55, 0.68, 0.78) * pow(mdot, 30.0) * 0.60;

	// Crisp twinkling stars in upper sky
	if (dir.y > 0.05) {
		vec2 uv_star = vec2(atan(dir.x, -dir.z) * 250.0, dir.y * 250.0);
		vec2 grid = floor(uv_star);
		vec2 f = fract(uv_star) - 0.5;
		float r = hash21(grid);
		if (r > 0.991 && length(f) < 0.34) {
			float tw = 0.5 + 0.5 * sin(TIME * 2.2 + r * 80.0);
			col += vec3(0.84, 0.92, 1.0) * tw * smoothstep(0.05, 0.25, dir.y);
		}
	}

	COLOR = col;
}
