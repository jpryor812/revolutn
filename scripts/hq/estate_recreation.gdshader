shader_type spatial;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool water = false;

void fragment() {
	if (water) {
		vec2 p = UV * vec2(9.4, 7.32);
		// Pale blue tile seams show through ripples. Keep swimmers' lanes clear.
		vec2 wave = p + .046 * sin(p.yx * vec2(5., 3.) + TIME * .8);
		float swell = sin(wave.y * 4.1 + TIME) + cos(wave.x * 4.8 - TIME * .56);
		vec2 tile = abs(fract(wave * 3.0) - .5);
		float grout = smoothstep(.42, .49, max(tile.x, tile.y));
		float edge = min(min(p.x, 9.4 - p.x), min(p.y, 7.32 - p.y));
		vec3 cyan = mix(vec3(.08,.55,.60), vec3(.012,.30,.41), smoothstep(.0, .8, edge));
		ALBEDO = cyan + vec3(.06,.09,.1) * (grout * .55 + smoothstep(1.2, 2., swell));
		ROUGHNESS = .29;
	} else {
		vec3 lawn = texture(grass, UV * vec2(5., 3.2)).rgb;
		float cut = floor(UV.x * 10.);
		vec3 dye = mix(vec3(.62,.81,.96), vec3(.92,1.,1.06),mod(cut,2.));
		ALBEDO = lawn * dye;
		ROUGHNESS = .91;
	}
}
