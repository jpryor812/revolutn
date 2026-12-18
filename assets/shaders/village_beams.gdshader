shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Shafts of sun through the trees along the creek. Each quad stands along the sun's line and
// turns to face the eye. INSTANCE_CUSTOM: length, width, strength, phase.
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform vec4 colour : source_color = vec4(1.0, .92, .70, 1.0);
uniform float level = 0.0;
varying float fade;
varying flat float phase;
void vertex(){
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 at = foot + to_sun * INSTANCE_CUSTOM.r * .5;
	vec3 look = normalize(CAMERA_POSITION_WORLD - at);
	vec3 side = normalize(cross(to_sun, look) + vec3(1e-5));
	float up = 1.0 - UV.y;
	vec3 w = foot + to_sun * INSTANCE_CUSTOM.r * up + side * (UV.x - .5) * INSTANCE_CUSTOM.g * mix(1.25, .8, up);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	float far = distance(CAMERA_POSITION_WORLD, at);
	// Not in your face, not from across the valley, not from overhead.
	fade = smoothstep(3.0, 9.0, far) * smoothstep(70.0, 35.0, far) * smoothstep(.85, .45, abs(dot(look, to_sun))) * INSTANCE_CUSTOM.b * level;
	fade *= smoothstep(22.0, 12.0, CAMERA_POSITION_WORLD.y);
	phase = INSTANCE_CUSTOM.a;
}
void fragment(){
	float x = abs(UV.x * 2.0 - 1.0);
	float streak = .7 + .3 * sin(UV.x * 23.0 + phase * 40.0 + TIME * .25) * sin(UV.x * 9.0 - TIME * .17 + phase * 12.0);
	float a = pow(1.0 - x, 1.6) * smoothstep(0.0, .35, UV.y) * smoothstep(1.0, .72, UV.y) * streak;
	ALBEDO = colour.rgb * a * fade;
}
