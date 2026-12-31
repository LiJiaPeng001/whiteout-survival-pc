shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 snow_base : source_color = vec3(0.70, 0.78, 0.87);
uniform vec3 snow_cool : source_color = vec3(0.55, 0.66, 0.78);
uniform vec3 snow_warm : source_color = vec3(0.82, 0.86, 0.90);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 p = world_pos.xz;
	float n = noise(p * 0.18) * 0.55 + noise(p * 0.55) * 0.30 + noise(p * 1.7) * 0.15;
	vec3 col = mix(snow_cool, snow_base, smoothstep(0.25, 0.7, n));
	col = mix(col, snow_warm, smoothstep(0.62, 0.95, n) * 0.55);
	// faint wind drifts
	float drift = sin(p.x * 0.35 + p.y * 0.12) * 0.5 + 0.5;
	col = mix(col, snow_cool, drift * 0.08);
	ALBEDO = col;
	ROUGHNESS = 0.92;
}
