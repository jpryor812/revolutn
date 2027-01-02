shader_type spatial;
render_mode cull_disabled;

// Temporary timber cladding on the actual building geometry. Reveal from
// the foundation up, then remove this material to expose the finish.
uniform float ground;
uniform float built;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float height = world.y - ground;
	if (height > built) { discard; }
	float plank = height * 3.5;
	float grain = sin(dot(world.xz, vec2(1.2, 2.1)) + height * 85.0);
	float shade = fract(sin(floor(plank) * 17.3) * 195.7);
	vec3 timber = mix(vec3(0.34, 0.13, 0.043), vec3(0.73, 0.39, 0.14), shade);
	float seam = smoothstep(0.0, max(0.05, fwidth(plank)), fract(plank));
	ALBEDO = timber * (0.63 + seam * 0.37 + grain * 0.04);
	ROUGHNESS = 0.86;
}
