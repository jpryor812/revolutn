// Slow shadows of the trade-wind clouds, the same on ground, leaves and roofs.
uniform float cloud_shadow = 1.0;
vec3 cloud_tint(sampler2D noise, vec3 at){
	vec2 p = at.xz * .0021 + at.y * .0008 - TIME * vec2(.0011, .0003);
	float c = texture(noise, p).b * .68 + texture(noise, p * 2.7 + .4).b * .32;
	return mix(vec3(1.0), vec3(.60, .69, .84), smoothstep(.53, .61, c) * cloud_shadow);
}
