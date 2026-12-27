shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D grass: source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D earth: source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand: source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock: source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex: repeat_enable, filter_linear_mipmap;
varying vec3 pos;
varying float slope;
void vertex() {
	pos=VERTEX;
	slope=NORMAL.y;
}
void fragment() {
	vec2 p=pos.xz;
	float n=texture(noise_tex,p*.006).g;
	float detail=texture(noise_tex,p*.072).b;
	float j=n*0.5+detail*.26;
	vec2 shift=texture(noise_tex,p*.037).gb*.22;
	vec3 blades=texture(grass,p*.33+shift).rgb;
	vec3 pasture=mix(blades,texture(grass,p.yx*.1+shift).rgb,.42)*mix(vec3(.58,.83,.47),vec3(1.09,.97,.62),n);
	vec3 dust=texture(earth,p*.21).rgb;
	vec3 beach=texture(sand,p*.24).rgb;
	vec3 crag=texture(rock,p*.103).rgb;
	float bare=smoothstep(.38,.77,j)*.55;
	float track=(1.-smoothstep(2.3,3.4,abs(p.x)+j))*smoothstep(12.,21.,-p.y);
	float plaza=1.-smoothstep(8.,14.,length(p*vec2(.93,.81))+detail*3.);
	float path=max(track,plaza);
	vec3 base=mix(pasture,dust,max(bare,path*.87));
	base=mix(base,beach,1.-smoothstep(.67,1.68,pos.y+j-.45));
	base=mix(base,crag,max(smoothstep(13.,44.,pos.y+15.*j),1.-smoothstep(.63,.93,slope)));
	ALBEDO=base*mix(.51,1.08,smoothstep(-.15,.46,pos.y))*(.82+.35*n);
	ROUGHNESS=.89;
}
