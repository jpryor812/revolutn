shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// All the village's small lights in one draw, so they show from any height.
// INSTANCE_CUSTOM: colour, kind: 0 window pane, 1 halo, 2 pool on the ground, 3 firefly.
uniform float level = 0.0;
varying flat vec4 what;
varying float flick;
void vertex(){
	what = INSTANCE_CUSTOM;
	vec3 at = MODEL_MATRIX[3].xyz;
	float seed = fract(sin(dot(at.xz, vec2(12.9, 78.2))) * 43758.5);
	flick = .9 + .1 * sin(TIME * 7.0 * (.6 + seed) + seed * 40.0) * sin(TIME * 3.1 + seed * 9.0);
	if (what.a > .5 && what.a < 1.5 || what.a > 2.5) {
		float s = length(MODEL_MATRIX[1].xyz);
		if (what.a > 2.5) {
			at += vec3(sin(TIME * .5 + seed * 20.0), .5 * sin(TIME * .8 + seed * 31.0), cos(TIME * .43 + seed * 13.0)) * 1.1;
			flick = smoothstep(.1, .9, sin(TIME * 1.4 + seed * 60.0));
		}
		// Far halos hold a minimum size on screen.
		float far = length((VIEW_MATRIX * vec4(at, 1.0)).xyz);
		s = max(s, far * (what.a > 2.5 ? .004 : .016));
		mat4 m = mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, vec4(at, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * m;
		MODELVIEW_MATRIX[3].xyz *= 1.0 - .35 / max(far, 1.0);   // a step toward the eye, clear of its own lamp
	}
}
void fragment(){
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	float a;
	if (what.a < .5) a = (.75 + .35 * (1.0 - UV.y)) * step(.06, abs(q.x)) * step(.05, abs(q.y + .12)) * .95;
	else if (what.a < 1.5) a = pow(max(1.0 - d, 0.0), 2.2) * .85 + smoothstep(.22, .0, d) * .5;
	else if (what.a < 2.5) a = pow(max(1.0 - d, 0.0), 1.5) * .40;
	else a = pow(max(1.0 - d, 0.0), 1.6) * 1.3;
	vec3 c = pow(what.rgb, vec3(2.2));
	ALBEDO = c * a * level * flick;
}
