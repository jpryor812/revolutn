shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D grass: source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D earth: source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand: source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock: source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex: repeat_enable, filter_linear_mipmap;
uniform sampler2D wear: repeat_disable, filter_linear;
#include "res://assets/shaders/village_clouds.gdshaderinc"
varying vec3 pos;
varying float slope;
void vertex() {
	pos=VERTEX;
	slope=NORMAL.y;
}
void fragment() {
	vec2 p=pos.xz;
	// Only the blue channel contains cloud noise. Red and green encode masonry.
	float broad=texture(noise_tex,p*.0047+.19).b;
	float tuft=texture(noise_tex,p*.022).b;
	float fleck=texture(noise_tex,p*.117).b;
	float patchiness=broad*.55+tuft*.32+fleck*.13;
	vec2 drift=(vec2(broad,tuft)-.5)*.075;
	vec2 rotated=mat2(vec2(.8,.6),vec2(-.6,.8))*p;
	vec3 blades=mix(texture(grass,p*.30+drift).rgb,texture(grass,rotated*.116).rgb,.39);
	vec3 pasture=blades*mix(vec3(.49,.68,.74),vec3(1.19,.96,.53),smoothstep(.29,.72,patchiness));
	float straw=smoothstep(.53,.76,patchiness+(fleck-.5)*.09);
	pasture=mix(pasture,pasture.g*vec3(1.07,.99,.41),straw*.58);
	vec3 dust=texture(earth,p*.21).rgb;
	vec3 beach=texture(sand,p*.19).rgb;
	vec3 crag=texture(rock,p*.103).rgb;
	// Packed shoulders follow the changing settlement. The main trail continues
	// north as a pair of wheel marks, with a narrow strip of grass in the middle.
	float jitter=tuft-.5+(fleck-.5)*.72;
	float apron=texture(wear,UV).r;
	float shoulder=smoothstep(.06,.99,apron+jitter*.32);
	// The CPU records the lane centre and slope correction for each terrain row.
	float x=abs((p.x-UV2.x)/max(1.,UV2.y)+.48*jitter);
	float wheel=1.-smoothstep(.19,.69,abs(x-1.02));
	float track=(1.-smoothstep(1.9,3.1,x+jitter))*smoothstep(6.,15.,-p.y);
	float plaza=1.-smoothstep(7.,12.,length(p*vec2(.93,.86))+jitter*2.);
	float wide=smoothstep(55.,220.,CAMERA_POSITION_WORLD.y);
	// At survey scale the thin wheel tracks otherwise disappear between pixels.
	track*=mix(1.,1.32,wide);
	float path=clamp(max(shoulder,max(track*(.68+wheel*.29),plaza*.89)),0.,1.);
	vec3 base=mix(pasture,dust,max(straw*.21,path));
	base*=1.-.17*smoothstep(.78,1.,apron);
	base*=1.-wide*.18*smoothstep(.1,.94,apron);
	base*=mix(vec3(1.),vec3(.92,1.02,.91),wide*(1.-shoulder));
	float bank=pos.y+.44*jitter+.54*(broad-.5);
	float wet=1.-smoothstep(.06,.56,pos.y+jitter*.14);
	beach*=mix(vec3(.91,.94,.99),vec3(.49,.59,.67),wet);
	base=mix(base,beach,1.-smoothstep(.85,1.70,bank));
	base=mix(base,crag,max(smoothstep(10.,40.,pos.y+11.*jitter),1.-smoothstep(.63,.93,slope)));
	// As the camera rises, distinguish buildable land from the backdrop.
	float edge=max(abs(p.x)-400.,-680.-p.y);
	float outside=smoothstep(-1.,9.,edge)*wide;
	base=mix(base,vec3(.055,.128,.132)+base*.22,outside);
	float seam=1.-smoothstep(.25,1.15,abs(edge)/max(1.,fwidth(edge)));
	float dash=step(.28,fract((p.x+p.y)/11.));
	base=mix(base,vec3(.94,.68,.24),.72*wide*seam*dash);
	ALBEDO=base*(.88+.21*tuft)*cloud_tint(noise_tex,pos);
	ROUGHNESS=mix(.91,.48,wet);
}
