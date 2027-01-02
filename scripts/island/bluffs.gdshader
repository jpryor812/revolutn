shader_type spatial;
uniform sampler2D grass_map:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D rock_map:source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D sand_map:source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D earth_map:source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D height_b_map:repeat_enable,filter_linear_mipmap;
varying vec3 pos;
varying vec3 norm;
void vertex(){
	pos=VERTEX;
	norm=NORMAL;
}
void fragment(){
	vec2 p=pos.xz;
	float macro=texture(height_b_map,p*.039).b;
	float meso=texture(height_b_map,p*.132).b;
	float noise=texture(height_b_map,p*.009).g;
	vec3 lawn=texture(grass_map,p*.39).rgb;
	vec3 dust=texture(earth_map,p*.33).rgb;
	vec3 beach=texture(sand_map,p*.23).rgb;
	vec3 face=texture(rock_map,(abs(norm.x)>abs(norm.z)?pos.zy:pos.xy)*.19).rgb;
	float scuff=smoothstep(.49,.73,.54*macro+.32*meso+.14*noise);
	vec3 tint=mix(vec3(.56,.68,.52),vec3(1.07,1.,.86),macro);
	vec3 land=mix(lawn*tint,dust,scuff*.7);
	float sand=smoothstep(10.6,13.3,pos.y+meso*1.1);
	land=mix(beach,land,smoothstep(.32,1.,sand));
	if(length(p)<70.) land=mix(lawn*vec3(.34,.57,.42),land,smoothstep(10.,14.,pos.y));
	land=mix(face*vec3(.85,.83,.76),land,smoothstep(.39,.84,norm.y+meso*.23-.12));
	ALBEDO=land;
	ROUGHNESS=.93;
}
