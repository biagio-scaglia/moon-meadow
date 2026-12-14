shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform float charge = 1.0;
uniform float alpha_scale = 1.0;
uniform vec3 primary_col : source_color = vec3(0.78, 0.34, 1.0);
uniform vec3 secondary_col : source_color = vec3(0.42, 0.12, 0.88);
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

float sd_eq_triangle(vec2 p, float r) {
	const float k = 1.7320508;
	p.x = abs(p.x) - r;
	p.y = p.y + r / k;
	if (p.x + k * p.y > 0.0) {
		p = vec2(p.x - k * p.y, -k * p.x - p.y) * 0.5;
	}
	p.x -= clamp(p.x, -2.0 * r, 0.0);
	return -length(p) * sign(p.y);
}

vec2 rot2(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void fragment() {
	// Crisp PS1 pixelation in local quad space [-1, 1]
	vec2 q_uv = floor(UV * 96.0) / 96.0;
	vec2 p = q_uv * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}

	float ang = atan(p.y, p.x);

	// Outer double arcane ring + rotating rune ticks
	float ring_out = smoothstep(0.035, 0.005, abs(r - 0.91));
	float ring_mid = smoothstep(0.025, 0.004, abs(r - 0.78));
	float runes = step(0.35, sin(ang * 18.0 + TIME * 2.8)) * smoothstep(0.055, 0.01, abs(r - 0.845));

	// Counter-rotating 6-pointed star (hexagram)
	vec2 p_star = rot2(p, -TIME * 1.15);
	float d1 = abs(sd_eq_triangle(p_star, 0.45));
	float d2 = abs(sd_eq_triangle(vec2(p_star.x, -p_star.y), 0.45));
	float star = smoothstep(0.032, 0.005, min(d1, d2)) * step(r, 0.80);

	// Inner ring + crescent moon core
	float ring_in = smoothstep(0.025, 0.004, abs(r - 0.36));
	vec2 pm = rot2(p, TIME * 0.8);
	float moon_outer = smoothstep(0.22, 0.19, length(pm));
	float moon_cut = smoothstep(0.18, 0.15, length(pm - vec2(0.08, 0.04)));
	float moon = clamp(moon_outer - moon_cut, 0.0, 1.0);

	// Soft core aura
	float aura = pow(max(0.0, 1.0 - r), 2.8) * (0.28 + 0.25 * charge);

	float pattern = clamp(ring_out + ring_mid + runes * 0.85 + star * 0.9 + ring_in + moon * 0.9, 0.0, 1.0);
	float pulse = 0.88 + 0.12 * sin(TIME * 7.0);
	vec3 col = mix(secondary_col, primary_col, 0.45 + 0.55 * pattern);
	col = mix(col, vec3(0.92, 0.98, 1.0), moon * 0.6 + pattern * 0.35);

	float a = clamp((pattern * 0.95 + aura) * alpha_scale * pulse, 0.0, 1.0);
	ALBEDO = col * (1.2 + 0.5 * charge);
	ALPHA = a;
}
