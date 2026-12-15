shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D path_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D path_mask : filter_linear, repeat_disable;
uniform float map_size = 140.0;
uniform vec2 map_center = vec2(0.0);   // centro della zona (il Bosco delle Foglie sta lontano dalla radura)
uniform vec4 tint_color : source_color = vec4(0.84, 1.0, 0.88, 1.0);
uniform vec4 path_tint : source_color = vec4(0.86, 0.80, 0.70, 1.0);
uniform vec2 psx_res = vec2(213.0, 120.0);

varying vec2 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	vec4 snapped = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (abs(snapped.w) > 0.0001) {
		snapped.xyz /= snapped.w;
		snapped.xy = floor(psx_res * snapped.xy + 0.5) / psx_res;
		snapped.xyz *= snapped.w;
	}
	POSITION = snapped;
}

void fragment() {
	vec3 grass = texture(albedo_tex, UV).rgb * tint_color.rgb;
	vec3 gravel = texture(path_tex, v_world * 0.45).rgb * path_tint.rgb;
	// Bordo sgranato: il sentiero si sfrangia nell'erba in stile PS1
	float grain = fract(sin(dot(floor(v_world * 6.0), vec2(12.9898, 78.233))) * 43758.5453);
	float m = texture(path_mask, (v_world - map_center) / map_size + 0.5).r;
	float on_path = step(0.5, m + (grain - 0.5) * 0.45);
	ALBEDO = mix(grass, gravel, on_path) * COLOR.rgb;
	ROUGHNESS = 0.95;
}
