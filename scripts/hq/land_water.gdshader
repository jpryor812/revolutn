shader_type spatial;
render_mode cull_disabled;
uniform sampler2D noise_tex: repeat_enable, filter_linear_mipmap;
uniform sampler2D bed: repeat_disable, filter_linear;
uniform vec4 bed_rect;
varying vec3 pos;
void vertex(){
	pos=VERTEX;
}
void fragment(){
	vec2 p=pos.xz;
	vec2 uv=(p-bed_rect.xy)/bed_rect.zw;
	vec2 edge=min(uv,1.-uv)*bed_rect.zw;
	float inland=smoothstep(0.,6.,min(edge.x,edge.y));
	float depth=mix(2.,clamp(-texture(bed,uv).r,0.,2.),inland);
	float sea=smoothstep(52.,79.,p.y);
	vec2 current=mix(vec2(.004,-.048),vec2(.016,.031),sea)*TIME;
	float swell=texture(noise_tex,p*vec2(.022,.061)+current).b;
	float cross_wave=texture(noise_tex,p.yx*vec2(.109,.039)-current*.63).b;
	float ripple=texture(noise_tex,p*vec2(.117,.29)+current*1.7).b;
	float shoal=texture(noise_tex,p*.008+.28).b;
	float cut=smoothstep(82.,141.,p.y+26.*(shoal-.5)+6.*(swell-.5));
	vec3 bay=mix(vec3(.17,.49,.39),vec3(.012,.29,.31),smoothstep(.04,1.95,depth));
	vec3 creek=mix(vec3(.086,.26,.17),vec3(.011,.106,.118),smoothstep(.0,1.55,depth));
	vec3 water=mix(creek,mix(bay,vec3(.006,.071,.174),cut),sea);
	water*=.69+.36*shoal+.26*swell;
	// Broken wave crests travel over the submerged beach towards the strand.
	float lace=.48*swell+.31*cross_wave+.21*ripple;
	float breaker=sin(depth*8.4+TIME*1.64+4.*swell+2.*cross_wave);
	float wash=(1.-smoothstep(.04,.30,depth+.29*(lace-.5)));
	float crest=smoothstep(.68,1.,breaker)*smoothstep(.36,.64,lace)*(1.-smoothstep(.5,1.82,depth));
	float foam=max(wash*.72,crest)*mix(.18,.85,sea);
	float glint=smoothstep(.68,.82,ripple*.51+cross_wave*.49);
	ALBEDO=mix(water,vec3(.68,.90,.81),max(foam,.33*glint));
	vec3 n=vec3((cross_wave-swell)*.16,1.,(ripple-.5)*.24+(swell-.5)*.11);
	NORMAL=normalize(mat3(VIEW_MATRIX)*n);
	ROUGHNESS=.30+.43*foam;
	SPECULAR=.29;
}
