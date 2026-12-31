shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_disabled;

uniform vec3 rock_dark : source_color = vec3(0.22, 0.24, 0.30);
uniform vec3 rock_mid : source_color = vec3(0.36, 0.38, 0.44);
uniform vec3 rock_light : source_color = vec3(0.52, 0.54, 0.58);
uniform vec3 rock_cool : source_color = vec3(0.30, 0.34, 0.42);
uniform vec3 snow_col : source_color = vec3(0.88, 0.91, 0.96);
uniform float snow_line : hint_range(0.0, 20.0) = 9.2;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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
	vec3 n = normalize(world_normal);
	float along = world_pos.x * 0.85 + world_pos.z * 0.65;
	float blotch = noise(vec2(along * 0.18, world_pos.y * 0.22));
	float fine = noise(vec2(along * 0.95, world_pos.y * 0.55));
	vec3 col = mix(rock_dark, rock_mid, blotch);
	col = mix(col, rock_cool, smoothstep(0.35, 0.8, fine) * 0.40);
	col = mix(col, rock_light, smoothstep(0.68, 0.95, blotch) * 0.28);
	float strata = sin(world_pos.y * 0.75 + blotch * 6.0 + along * 0.40) * 0.5 + 0.5;
	col = mix(col, rock_dark, smoothstep(0.35, 0.88, strata) * 0.55);
	float crack = smoothstep(0.72, 0.92, noise(vec2(along * 1.35, world_pos.y * 0.10)));
	col = mix(col, rock_dark * 0.65, crack * 0.80);
	float vcrack = smoothstep(0.76, 0.94, noise(vec2(along * 2.6, world_pos.y * 0.07)));
	col = mix(col, rock_dark * 0.55, vcrack * 0.70);
	float facet = 0.68 + 0.38 * abs(n.x) + 0.26 * abs(n.z) + 0.08 * n.y;
	col *= facet;
	float up = smoothstep(0.82, 0.98, n.y);
	float snow = up * (0.40 + 0.45 * noise(vec2(along * 0.45, world_pos.y * 0.35)));
	snow *= smoothstep(2.5, 9.0, world_pos.y);
	snow += up * 0.35 * smoothstep(0.55, 0.95, n.y);
	// Keep near-vertical faces dark rock; snow only on ledges/tops.
	float vertical = 1.0 - smoothstep(0.15, 0.55, abs(n.y));
	col = mix(col, rock_dark * 0.85, vertical * 0.35);
	col = mix(col, snow_col, clamp(snow, 0.0, 1.0) * 0.70);
	ALBEDO = col;
	EMISSION = col * 0.10;
	ROUGHNESS = 0.96;
}

