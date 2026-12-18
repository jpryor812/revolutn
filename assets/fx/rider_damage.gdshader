shader_type canvas_item;
render_mode unshaded;
// The HUD owns timing. Keep the reticle and actors clear of the red wash.
uniform vec2 direction = vec2(0.);
void fragment() {
	vec2 p = UV * 2. - 1.;
	float radius = length(p);
	float bearing = max(0.,dot(direction,p/max(.001,radius)));
	float edge = smoothstep(.43,1.27,radius);
	float pulse = smoothstep(.63,1.04,max(abs(p.x),abs(p.y)));
	float glow = edge * (.63+1.48*bearing*bearing) + .42*pulse;
	COLOR = vec4(mix(vec3(.24,.012,.007),vec3(.78,.075,.021),bearing*.75),COLOR.a*glow);
}
