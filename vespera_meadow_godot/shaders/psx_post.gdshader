shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float color_levels = 31.0; // 5-bit per channel RGB555
uniform float dither_strength = 0.55;

float bayer4x4(vec2 pos) {
	int x = int(mod(pos.x, 4.0));
	int y = int(mod(pos.y, 4.0));
	int idx = x + y * 4;
	if (idx == 0)  return  0.0 / 16.0 - 0.5;
	if (idx == 1)  return  8.0 / 16.0 - 0.5;
	if (idx == 2)  return  2.0 / 16.0 - 0.5;
	if (idx == 3)  return 10.0 / 16.0 - 0.5;
	if (idx == 4)  return 12.0 / 16.0 - 0.5;
	if (idx == 5)  return  4.0 / 16.0 - 0.5;
	if (idx == 6)  return 14.0 / 16.0 - 0.5;
	if (idx == 7)  return  6.0 / 16.0 - 0.5;
	if (idx == 8)  return  3.0 / 16.0 - 0.5;
	if (idx == 9)  return 11.0 / 16.0 - 0.5;
	if (idx == 10) return  1.0 / 16.0 - 0.5;
	if (idx == 11) return  9.0 / 16.0 - 0.5;
	if (idx == 12) return 15.0 / 16.0 - 0.5;
	if (idx == 13) return  7.0 / 16.0 - 0.5;
	if (idx == 14) return 13.0 / 16.0 - 0.5;
	return 5.0 / 16.0 - 0.5;
}

void fragment() {
	vec3 col = texture(screen_tex, SCREEN_UV).rgb;
	vec2 px = floor(FRAGCOORD.xy / 3.0);
	float d = bayer4x4(px) * (dither_strength / color_levels);
	col = clamp(floor((col + d) * color_levels + 0.5) / color_levels, 0.0, 1.0);
	COLOR = vec4(col, 1.0);
}
