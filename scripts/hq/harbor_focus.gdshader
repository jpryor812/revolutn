shader_type canvas_item;
render_mode unshaded;

// The leader sits in a separate, sharp portrait plane above this background.
// A soft aperture separates the silhouette from tree leaves and roof tiles.
void fragment() {
	vec2 step_uv = vec2(TEXTURE_PIXEL_SIZE.x / TEXTURE_PIXEL_SIZE.y, 1.) * .006;
	vec3 c = texture(TEXTURE, UV).rgb;
	for (int k=1; k<15; ++k) {
		float angle = 2.399963 * float(k);
		vec2 offset = vec2(cos(angle),sin(angle)) * sqrt(float(k)/14.);
		c += texture(TEXTURE, clamp(UV + offset * step_uv, vec2(.001), vec2(.999))).rgb;
	}
	c /= 15.;
	float edge = smoothstep(.13,.62,length((UV-vec2(.5,.30))*vec2(1.2,1.)));
	vec3 shade = mix(vec3(.95,.96,.97),vec3(.55,.64,.65),edge);
	COLOR = vec4(mix(c,vec3(.12,.24,.23),.12)*shade,1.);
}
