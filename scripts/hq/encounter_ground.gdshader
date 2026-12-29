shader_type spatial;
uniform sampler2D grass : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D earth : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sett : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform bool palace;
uniform bool convoy;
uniform vec3 soil : source_color;
varying vec2 point;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.)).xz;
}

void fragment() {
	vec2 p = point;
	float patchiness = texture(noise_tex,p*.013).g;
	float grain = texture(noise_tex,p*.092).b;
	float rough_edge = (patchiness-.5)*2. + grain-.5;
	vec3 turf = texture(grass,p*.28).rgb * mix(vec3(.58,.76,.52),vec3(1.12,1.04,.74),patchiness);
	vec3 road = texture(earth,p*.23).rgb * soil;
	// world/north_road.branch, rotated to run north from the trailhead.
	float t = p.y + 23.;
	float bend = convoy ? 9.*sin(t*.036)+4.*sin(t*.073) : 0.;
	float along = abs(p.x-bend);
	float across = abs(p.y+4.);
	float path = min(along-4.7,across-2.7);
	float square = length(vec2(p.x,p.y+8.)*vec2(.87,1.)) - 9.;
	float line = abs(along-1.1+.22*sin(p.y*.32)+.14*grain);
	float wear = 1.-smoothstep(.08,.31,line);
	float dirt = convoy ? along-2.5 : min(path,square);
	vec3 color = mix(turf, road*(1.05-wear*.27), 1.-smoothstep(-.75,1.75,dirt+rough_edge));
	if (palace) {
		float aisle = min(along-7.,across-3.);
		float court = max(along-28.,abs(p.y+37.)-9.);
		float border = min(aisle,court);
		vec3 paving = texture(sett,p*.29).rgb * vec3(1.28,1.13,.96);
		paving *= mix(vec3(1.),vec3(.65,.35,.28),1.-smoothstep(.15,.21,abs(border+.67)));
		color = mix(turf,paving,1.-smoothstep(-.07,.06,border));
	}
	ALBEDO = color*(.83+.28*patchiness+.12*grain);
	ROUGHNESS = .9;
}
