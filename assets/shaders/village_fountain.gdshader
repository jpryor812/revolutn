shader_type spatial;
render_mode cull_disabled, blend_mix, depth_draw_never;
// The fountain's falls (vertex paint white) and its pool (black).
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;
void fragment(){
	float fall = step(.5, COLOR.r);
	float r = texture(ripples, vec2(UV.x * .35, UV.y * .25 - TIME * .75)).b;
	float strands = smoothstep(.36, .62, r) * (1.0 - .35 * abs(UV.x - .5) * 2.0);
	float d = length(UV);
	float rings = sin(d * 17.0 - TIME * 5.0) * .5 + .5;
	float n = texture(ripples, UV * .22 + TIME * .04).b;
	vec3 pool = mix(vec3(.02, .34, .36), vec3(.45, .85, .84), smoothstep(.62, .95, rings * .45 + n * .75));
	ALBEDO = mix(pool, vec3(.82, .95, .97), fall);
	ALPHA = mix(.86, .30 + .6 * strands, fall);
	ROUGHNESS = .12;
	SPECULAR = .5;
}
