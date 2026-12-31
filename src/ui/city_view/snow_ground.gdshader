shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 snow_base : source_color = vec3(0.66, 0.74, 0.84);
uniform vec3 snow_cool : source_color = vec3(0.46, 0.58, 0.72);
uniform vec3 snow_warm : source_color = vec3(0.80, 0.84, 0.88);
uniform vec3 snow_packed : source_color = vec3(0.58, 0.62, 0.66);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = sin(world_pos.x * 0.22) * cos(world_pos.z * 0.18) * 0.16;
	h += sin(world_pos.x * 0.55 + world_pos.z * 0.31) * 0.11;
	h += sin(world_pos.x * 0.09 - world_pos.z * 0.13) * 0.22;
	VERTEX.y += h;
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
	float n = noise(p * 0.16) * 0.5 + noise(p * 0.48) * 0.32 + noise(p * 1.6) * 0.18;
	vec3 col = mix(snow_cool, snow_base, smoothstep(0.22, 0.68, n));
	col = mix(col, snow_warm, smoothstep(0.62, 0.96, n) * 0.45);
	float drift = sin(p.x * 0.28 + p.y * 0.11) * 0.5 + 0.5;
	col = mix(col, snow_cool, drift * 0.34);
	float packed = smoothstep(0.58, 0.82, noise(p * 0.33 + vec2(4.0, 1.7)));
	col = mix(col, snow_packed, packed * 0.38);
	float sparkle = step(0.965, hash(floor(p * 3.4)));
	col += vec3(sparkle * 0.06);
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
