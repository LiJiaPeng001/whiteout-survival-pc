shader_type spatial;
render_mode diffuse_burley, specular_disabled, cull_disabled;

uniform vec3 rock_dark : source_color = vec3(0.10, 0.14, 0.24);
uniform vec3 rock_mid : source_color = vec3(0.18, 0.24, 0.38);
uniform vec3 rock_light : source_color = vec3(0.28, 0.34, 0.48);
uniform vec3 rock_cool : source_color = vec3(0.22, 0.28, 0.36);
uniform vec3 snow_col : source_color = vec3(0.88, 0.92, 0.96);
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
	float blotch = noise(vec2(along * 0.22, world_pos.y * 0.28));
	float fine = noise(vec2(along * 0.85, world_pos.y * 0.7));
	vec3 col = mix(rock_dark, rock_mid, blotch);
	col = mix(col, rock_cool, smoothstep(0.4, 0.85, fine) * 0.45);
	col = mix(col, rock_light, smoothstep(0.62, 0.92, blotch) * 0.35);
	// faint, warped strata, not regular horizontal steps
	float strata = sin(world_pos.y * 0.9 + blotch * 5.0 + along * 0.35) * 0.5 + 0.5;
	col = mix(col, rock_dark, smoothstep(0.38, 0.86, strata) * 0.48);
	// vertical cracks
	float crack = smoothstep(0.74, 0.9, noise(vec2(along * 1.15, world_pos.y * 0.12)));
	col = mix(col, rock_dark, crack * 0.75);
	float vcrack = smoothstep(0.78, 0.93, noise(vec2(along * 2.4, world_pos.y * 0.08)));
	col = mix(col, rock_dark * 0.7, vcrack * 0.65);
	float facet = 0.72 + 0.42 * abs(n.x) + 0.22 * abs(n.z) + 0.10 * n.y;
	col *= facet;
	// Only nearly horizontal crest/shelf tops get a light dusting — slanted faces stay dark rock.
	float up = smoothstep(0.88, 0.98, n.y);
	float snow = up * smoothstep(snow_line - 0.8, snow_line + 1.5, world_pos.y);
	snow *= 0.35 + 0.40 * noise(vec2(along * 0.7, world_pos.y * 0.4));
	col = mix(col, snow_col, clamp(snow, 0.0, 1.0));
	ALBEDO = col;
	EMISSION = col * 0.42;
	ROUGHNESS = 0.94;
}
