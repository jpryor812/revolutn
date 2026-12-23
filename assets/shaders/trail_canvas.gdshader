shader_type spatial;
render_mode cull_disabled;
uniform vec4 dye : source_color;
uniform bool pennant = false;
varying vec3 local;
void vertex() {
	local = VERTEX;
	if (pennant) {
		float free_edge = UV.x;
		VERTEX.z += free_edge * (.14*sin(TIME*3.5+VERTEX.x*5.)+.04*sin(TIME*6.+VERTEX.x*10.));
		VERTEX.y -= free_edge * (.1+.05*sin(TIME*3.5+VERTEX.x*4.));
	}
}
void fragment() {
	vec2 uv = pennant ? vec2(local.x/1.7,local.y)+.5 : vec2(local.z/4.6,local.y/3.4)+.5;
	float edge = min(uv.x,1.-uv.x);
	float band = 1.-smoothstep(.013,.017,abs(edge-.055));
	float fold = sin(uv.x*44.+.6*sin(uv.y*7.))*.08 + .04*sin(uv.x*97.+uv.y*2.);
	float seam = 1.-smoothstep(.0,.008,abs(fract(uv.x*4.+.5)-.5));
	float weave = sin(uv.x*920.)*sin(uv.y*730.)*.065*(1.-smoothstep(2.,8.,length(VERTEX)));
	vec3 cloth = mix(dye.rgb,vec3(.96,.69,.31),band*.85);
	if (pennant) {
		float diamond = abs(uv.x-.5)*1.6+abs(uv.y-.5);
		cloth = mix(cloth,vec3(1.,.8,.35),1.-smoothstep(.025,.04,abs(diamond-.27)));
	} else {
		cloth *= .48+.52*smoothstep(.0,.54,uv.y+fold*.19);
	}
	ALBEDO = cloth*(1.+fold+weave-.32*seam);
	ROUGHNESS=.92;
}
