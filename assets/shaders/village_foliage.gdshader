shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
// Every plant in the village. Vertex colour is the paint (linear), alpha is how much that
// part flutters (0 = trunk). UV2.y is how far the whole plant leans in the wind.
uniform bool ground_cover = false;   // grass: fades out with distance
uniform float fade_start = 26.0;
uniform float fade_end = 44.0;
uniform float variety = 1.0;
uniform float vivid = .80;           // how far greens keep their colour
uniform sampler2D leaves : filter_linear_mipmap, repeat_disable;   // tools_dev/make_foliage.py
uniform sampler2D banana : filter_linear_mipmap_anisotropic, repeat_disable;   // tools_dev/make_banana_leaf.py
uniform vec3 hero = vec3(0.0, -999.0, 0.0);   // the player's chest; village.gd sets it every frame
uniform float clear_view = 0.0;               // 1 while the player's own camera is in use
uniform vec4 heart = vec4(0.0, -20.0, 52.0, 112.0);   // village centre x/z and its half size
uniform sampler2D mottle : filter_linear_mipmap, repeat_enable;   // g = rock, b = cloudy noise
#include "res://assets/shaders/village_clouds.gdshaderinc"
varying float leaf;
varying float seed;
varying float view_distance;
varying vec3 local_;
varying float palm;
varying vec3 wp;
varying flat float kind;             // 0 plain, 1 painted leaves, 2 magenta, 3 scarlet, 4 lilac blossom, 5 banana leaf, 6 dead banana leaf
varying flat float canopy;           // 0 in the village, 1 deep in the jungle
varying vec3 crown;                  // which way the crown's surface faces, world space
float hash(vec2 p){ return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex(){
	local_ = VERTEX;
	kind = floor(UV2.x + .5);
	palm = step(.003, UV2.y / pow(max(VERTEX.y, .05), 1.5));
	vec3 root = MODEL_MATRIX[3].xyz;
	seed = hash(floor(root.xz * 7.0));
	leaf = COLOR.a;
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wp = p;
	view_distance = distance(CAMERA_POSITION_WORLD, p);
	// A slow breeze off the sea with gusts that travel across the village.
	float gust = .55 + .45 * sin(TIME * .55 - root.x * .045 - root.z * .06);
	float sway = sin(TIME * 1.1 + seed * 6.28 + root.x * .1) * .5 + .7 * gust;
	float flutter = sin(TIME * 3.1 + dot(p, vec3(1.7, 2.3, 1.3)) + seed * 6.28) * .5 + .5 * sin(TIME * 5.3 + dot(p, vec3(3.1, 1.1, 2.7)));
	vec3 push = vec3(-.6, 0.0, -.8) * sway * UV2.y;
	push += vec3(.35, .75, .25) * flutter * leaf * .055 * (.5 + gust);
	canopy = smoothstep(1.0, 1.75, length((root.xz - heart.xy) / heart.zw)) * (1.0 - float(ground_cover));
	crown = normalize(mat3(MODEL_MATRIX) * NORMAL);
	// Small plants bend away from your feet.
	vec2 from = p.xz - hero.xz;
	float near = 1.0 - smoothstep(.15, .95, length(from));
	float low = smoothstep(.04, .5, p.y - root.y) * (1.0 - smoothstep(1.0, 1.6, p.y - root.y)) * step(abs(root.y - hero.y + 1.1), 1.6);
	push += vec3(normalize(from + vec2(.001)).x * .34, -.22, normalize(from + vec2(.001)).y * .34) * near * low;
	mat3 inv = transpose(mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz)));
	VERTEX += inv * push / max(length(MODEL_MATRIX[1].xyz), .01);
}
void fragment(){
	if (ground_cover) {
		float fade = 1.0 - smoothstep(fade_start, fade_end, view_distance);
		if (fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(.06711, .00584)))) > fade) discard;
	}
	// Leaves between the camera and the player dissolve, so you never lose yourself.
	if (clear_view > .5 && !IN_SHADOW_PASS) {
		vec3 eye = CAMERA_POSITION_WORLD;
		vec3 line = hero - eye;
		float len = max(length(line), .01);
		float along = dot(wp - eye, line / len);
		float off = length(wp - eye - line / len * along);
		float open = 1.0 - smoothstep(.6, 1.0, off / mix(1.7, 1.15, clamp(along / len, 0.0, 1.0)));
		open *= step(0.0, along) * (1.0 - smoothstep(len - .7, len - .25, along));
		open = max(open, 1.0 - smoothstep(1.5, 3.1, length(wp - eye)));
		// Wading through a bush: the leaves round your body part as well.
		if (!ground_cover) open = max(open, 1.0 - smoothstep(.6, 1.15, length((wp - hero) * vec3(1.0, .62, 1.0))));
		if (fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(.06711, .00584)))) < open * 1.02) discard;
	}
	// Baked normals follow the crown, so keep them the same on both faces of a leaf.
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = normalize(mix(n, up, ground_cover ? .72 : .18 * leaf));
	vec3 col = COLOR.rgb;
	float green = step(col.r, col.g) * step(col.b, col.g) * variety;
	vec3 shift = mix(vec3(.70, .91, 1.12), vec3(1.24, 1.04, .62), seed);
	col *= mix(vec3(1.0), shift, green);
	if (kind > 4.5) {                 // banana leaf: ribs, bright midrib, torn dry edges, pale underside
		vec4 t = texture(banana, UV, -.5);
		float far = max(textureQueryLod(banana, UV).x, 0.0);
		if (t.a * (1.0 + far * .10) < .45) discard;
		col *= mix(.30, 1.28, t.r) * (FRONT_FACING ? vec3(1.0) : vec3(1.22, 1.12, 1.25));
		col = mix(col, kind < 5.5 ? vec3(.50, .56, .14) : vec3(.30, .20, .08), t.b * .8);
		col = mix(col, vec3(.26, .14, .045), t.g * .8);
	} else if (kind > .5) {
		vec4 t = texture(leaves, UV, -.6);
		float far = max(textureQueryLod(leaves, UV).x, 0.0);
		if (t.a * (1.0 + far * .09) < .40) discard;   // keep crowns full when the picture shrinks
		vec3 petal = kind < 1.5 ? vec3(1.0, .8, .3) : (kind < 2.5 ? vec3(.70, .012, .24) : (kind < 3.5 ? vec3(.66, .035, .012) : vec3(.36, .15, .66)));
		petal *= mix(vec3(.92, .9, .95), vec3(1.10, 1.25, 1.12), t.b);
		col *= mix(vec3(.90, 1.0, 1.02), vec3(1.16, 1.02, .78), t.b) * mix(.10, 1.22, t.r);
		col = mix(col, petal * mix(.50, 1.30, t.r), smoothstep(.15, .55, t.g));
	} else if (!ground_cover && leaf < .05) {
		if (col.r > col.g) {          // trunks: palm rings and bark streaks
			float ring = sin(local_.y * 21.0 + sin(local_.x * 9.0 + local_.z * 7.0) * .8);
			float bark = texture(mottle, vec2(atan(local_.x, local_.z) * .35, local_.y * .14)).b;
			float grain = texture(mottle, wp.xz * .8 + vec2(.05,.09)*wp.y).g;
			float lichen = smoothstep(.58,.74,.5*grain+.5*bark) * (1.-smoothstep(.6,3.1,local_.y));
			col *= mix(1.0, mix(.66, 1.08, smoothstep(-.85, .22, ring)), palm) * mix(.56, 1.32, bark);
			col *= mix(.62,1.16,grain) * mix(.62,1.0,smoothstep(.15,1.7,local_.y));
			col = mix(col,vec3(.113,.156,.053),lichen*.7);
		} else {                      // the leafy mass behind the leaves
			float clump = texture(mottle, wp.xz * .11 + wp.y * vec2(.07, .09)).b * .5 + texture(mottle, wp.zy * .29 + wp.x * .1).b * .5;
			col *= mix(.31, 1.29, smoothstep(.33, .66, clump));
			col *= mix(vec3(.51,.72,.74),vec3(1.10,1.0,.84),smoothstep(-.2,.84,crown.y));
		}
	}
	// Sunlit tops, cool bellies; the deep jungle one blue-green mass behind the village.
	if (!ground_cover && kind < 4.5 && leaf > .001 || canopy > .01) {
		float sky = clamp(crown.y * .5 + .5, 0.0, 1.0);
		col *= mix(vec3(.46, .60, .72), vec3(1.14, 1.06, .86), smoothstep(.15, .9, sky));
	}
	float lum = dot(col, vec3(.30, .59, .11));
	float leafy = step(col.b, col.g * 1.02) * step(col.r * .92, col.g);
	col = mix(col, mix(vec3(lum), col, vivid), leafy);
	col = mix(col, mix(vec3(lum), col, .86) * vec3(.64, .86, .92), canopy * .85);
	if (kind > .5 && kind < 4.5) {
		// Cool interior foliage, honey-coloured light at the upper leaf tips.
		float light = smoothstep(.12,.95,crown.y)*smoothstep(1.5,7.,local_.y);
		col *= mix(vec3(.78,.89,1.03),vec3(1.17,1.06,.81),light);
	}
	if (ground_cover) col = mix(vec3(lum), col, .80) * vec3(1.12, 1.0, .9);
	col *= cloud_tint(mottle, wp);
	ALBEDO = col;
	ROUGHNESS = kind > 4.5 ? (FRONT_FACING ? .36 : .7) : mix(.88, .55, min(leaf * 1.4, 1.0));
	SPECULAR = kind > 4.5 ? .42 : .28;
	BACKLIGHT = col * vec3(.85, .95, .35) * min(leaf * 1.6, 1.0) * (kind > 4.5 ? .62 : (kind > .5 ? .34 : .55)) * (1.0 - .5 * canopy);
}
