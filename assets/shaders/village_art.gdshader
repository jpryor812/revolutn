shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
// Every building, boat and stall. The paint is in the vertex colour, with corner shadow
// baked in; its alpha says what the face is made of and this adds the matching surface.
uniform sampler2D height_b : filter_linear_mipmap_anisotropic, repeat_enable; // b = cloudy noise, g = rock
uniform float night = 0.0;
#include "res://assets/shaders/village_clouds.gdshaderinc"
instance uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
instance uniform float flutter = 0.0;   // bunting and flags
varying vec3 wp;
varying vec3 world;
void vertex(){
	wp = VERTEX;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world = at;
	VERTEX += vec3(.02, .015, .16) * flutter * step(.02, abs(VERTEX.z)) * sin(TIME * 4.2 + at.x * 1.7 + at.z * 2.1);
	VERTEX.z += flutter * .05 * sin(TIME * 1.1 + at.x * .3);
}
void fragment(){
	float k = COLOR.a;
	vec3 col = COLOR.rgb;
	vec2 uv = k < .15 ? vec2(world.x + world.z, world.y) : UV;   // plaster runs unbroken from wall to wall
	float near = 1.0 - smoothstep(18.0, 55.0, length(VERTEX));
	float cloud = texture(height_b, uv * .19).b;
	float fine = texture(height_b, uv * .83 + .37).b;
	float h = 0.0;
	float rough = .86;
	float spec = .3;
	float metal = 0.0;
	if (k < .15) {            // lime plaster: soft blotches, a few chips, rain streaks
		col *= mix(vec3(1.0), tint, step(.05, k));
		col *= mix(.86, 1.10, smoothstep(.28, .72, cloud));
		float chip = smoothstep(.69, .73, fine * .55 + cloud * .5);
		col = mix(col, col * vec3(.78, .66, .55), chip * .7);
		h = fine * .010 - chip * .012;
		rough = .94;
	} else if (k < .3) {      // boards: grain along u
		float grain = texture(height_b, uv * vec2(.13, 2.6)).b;
		float hair = texture(height_b, uv * vec2(.5, 9.0) + .2).b;
		float wear = smoothstep(.66, .80, grain * .5 + cloud * .55);
		col *= mix(.84, 1.14, smoothstep(.25, .75, grain * .6 + hair * .4));
		col = mix(col, mix(col, vec3(.42, .35, .27), .5), wear * .35);
		h = (grain * .5 + hair * .5) * .010;
		rough = .80;
	} else if (k < .5) {      // clay, brick, tile, stone
		col *= mix(.70, 1.22, smoothstep(.25, .75, cloud * .45 + fine * .55));
		float moss = smoothstep(.60, .74, texture(height_b, wp.xz * .16 + wp.y * .1).b) * step(col.b * 1.9, col.r) * step(k, .43);
		col = mix(col, vec3(.10, .15, .045), moss * .28);
		h = fine * .012;
		rough = .88;
	} else if (k < .7) {      // straw, rope, palm thatch
		float straw = texture(height_b, uv * vec2(.35, 7.0)).b;
		col *= mix(.55, 1.35, smoothstep(.25, .75, straw));
		h = straw * .02;
		rough = .95;
	} else if (k < .9) {      // painted iron: gloss with rust blooms
		float rust = smoothstep(.645, .73, cloud * .6 + fine * .42);
		col = mix(col * mix(.9, 1.08, fine), vec3(.24, .075, .025) * mix(.7, 1.3, fine), rust * .55);
		rough = mix(.42, .95, rust);
		h = rust * .004;
		spec = .5;
	} else {                  // cloth and gloss paint
		col *= mix(.92, 1.07, fine);
		rough = .68;
	}
	ALBEDO = col * cloud_tint(height_b, world);
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = metal;
	// Relief from the same height, by screen derivatives.
	if (near > .01) {
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 r1 = cross(dy, NORMAL);
		vec3 r2 = cross(NORMAL, dx);
		float det = dot(dx, r1);
		vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
		NORMAL = normalize(abs(det) * NORMAL - g * near * .9 + NORMAL * 1e-7);
	}
}
