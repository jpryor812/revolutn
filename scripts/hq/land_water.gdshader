shader_type spatial;
render_mode cull_disabled;
uniform sampler2D noise_tex: repeat_enable, filter_linear_mipmap;
varying vec3 pos;
void vertex(){
	pos=VERTEX;
}
void fragment(){
	vec2 p=pos.xz;
	vec2 q=vec2(p.x*.03,p.y*.15);
	float swell=texture(noise_tex,q+vec2(TIME*.025,TIME*.035)).b;
	float chop=texture(noise_tex,q.yx*.32-vec2(TIME*.021,0.)).g;
	float shore=smoothstep(79.,162.,p.y+12.*chop);
	vec3 lagoon=mix(vec3(.03,.37,.35),vec3(.013,.115,.23),shore);
	float foam=smoothstep(.69,.86,swell*.46+chop*.54);
	ALBEDO=mix(lagoon*(.63+.75*chop),vec3(.62,.96,.84),foam);
	ROUGHNESS=.34;
	NORMAL=normalize(NORMAL+vec3((swell-.5)*.24,(chop-.5)*.09,0.));
}
