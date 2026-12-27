shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx;
// Lagoon, sea and creeks. Vertex colour r is how deep the bed is (0..1 = 0..9 m),
// g is 1 in a creek, b how far out from the shoreline (0..1 = 0..120 m). The scene depth gives the exact waterline for clear shallows and foam.
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;
uniform sampler2D broad : filter_linear_mipmap, repeat_enable;
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_colour = vec3(0.0);
varying vec3 wp;
varying vec4 kind;
void vertex(){
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	kind = COLOR;
	float open = smoothstep(.04, .5, COLOR.r);
	VERTEX.y += open * (.07 * sin(wp.x * .11 + wp.z * .23 + TIME * .9) + .05 * sin(wp.x * .31 - wp.z * .14 + TIME * 1.3));
}
void fragment(){
	float d = textureLod(scene_depth, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	vec3 bottom = (INV_VIEW_MATRIX * vec4(behind.xyz / behind.w, 1.0)).xyz;
	float clear = max(0.0, wp.y - bottom.y);          // vertical water depth under this pixel
	float dist = length(VERTEX);
	if (kind.a < .5) {
		// The Cobre's cross-stream coordinate follows its bends. Sample the
		// current downstream, accelerating as the bed drops into the pool.
		float band = (kind.b - .5) * 20.;
		float drop = clamp((wp.z + 1108.) / 16., 0., 1.);
		float grade = 6.375 * drop * (1. - drop);
		float falls = smoothstep(-1112., -1105., wp.z) * (1. - smoothstep(-1094., -1088., wp.z));
		vec2 uv = vec2(band, wp.z - TIME * 1.25);
		float swash = texture(ripples, uv * vec2(.21, .13)).b;
		float riffle = texture(ripples, uv * vec2(.41, .32) - vec2(.03, .14) * TIME).b;
		float boil = 1. - smoothstep(.3, 6.8, abs(wp.z + 1092. + (swash - .5) * 5.));
		float lanes = sin(band * 2.4 + 1.3 * sin(band * 1.6 + wp.y * .19));
		vec2 fall_uv = vec2(band * .24, (wp.z - wp.y) * .067 - TIME * .67);
		float strands = texture(ripples, fall_uv).b * .68 + texture(broad, fall_uv * vec2(1.7, .34)).b * .32;
		float spray = falls * smoothstep(.44, .71, strands + .085 * lanes);
		float churn = boil * smoothstep(.29, .63, .55 * swash + .45 * riffle);
		float shallows = 1. - smoothstep(.05, 1.12, clear);
		float lace = shallows * smoothstep(.54, .75, swash * .6 + riffle * .4);
		float foam = max(.27 * lace, max(.68 * spray, .84 * churn));
		vec3 col = mix(vec3(.008, .095, .105), vec3(.058, .235, .163), shallows);
		col += vec3(.015, .048, .05) * (strands + .3 * lanes) * falls;
		ALBEDO = mix(col, vec3(.53, .71, .68), foam);
		vec3 surface = vec3((swash - riffle) * .26, 1., grade + (riffle - .5) * .32);
		NORMAL = normalize((VIEW_MATRIX * vec4(surface, 0.)).xyz);
		ALPHA = mix(.86 - .32 * shallows, .99, max(falls, boil)) * smoothstep(.0, .035, clear + .004 * dist);
		ROUGHNESS = .24 + .58 * foam;
		SPECULAR = .14;
		EMISSION = vec3(0.);
	} else {
		float deep = kind.r * 9.0;
		float creek = kind.g;
		// Where the modelled seabed stops, trust the bed depth painted on the water instead.
		clear = mix(mix(min(clear, deep + .5), deep, smoothstep(.7, 1.0, kind.r)), clear, creek);
		float depth = mix(deep, clear, smoothstep(160.0, 60.0, dist));
		depth = mix(depth, clear, creek);
		vec2 p = wp.xz;
		float t = TIME;
		vec2 flow = mix(vec2(.012, -.018), vec2(.05, .03), creek) * t;
		float r1 = texture(ripples, p * .045 + flow).b;
		float r2 = texture(ripples, p.yx * .071 - flow * .8).b;
		float r3 = mix(texture(ripples, p * .19 + flow * 2.1).b, texture(ripples, mat2(vec2(.8, .6), vec2(-.6, .8)) * p * .013 + flow * .3).b, smoothstep(60.0, 220.0, dist));
		vec2 slope = vec2(r1 - r2, r2 - r1) * .10 + vec2(r3 - .5, texture(ripples, p.yx * .23 - flow * 1.7).b - .5) * .30;
		float calm = mix(1.0, .10, smoothstep(30.0, 260.0, dist));
		vec3 n = normalize(vec3(slope.x * calm, 1.0, slope.y * calm));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		// Glass over sand, then turquoise, then blue.
		vec3 col = mix(vec3(.035, .52, .47), vec3(.004, .38, .44), smoothstep(.15, 1.7, depth));
		col = mix(col, vec3(.004, .20, .33), smoothstep(1.6, 5.0, depth));
		col = mix(col, vec3(.003, .085, .20), smoothstep(5.0, 9.0, depth));
		float patch_ = texture(broad, p * .0065 + t * .0006).b;
		col *= mix(.78, 1.22, smoothstep(.3, .7, patch_));
		// Weed and coral heads: soft dark blots on the sand.
		float weed = smoothstep(.55, .66, texture(broad, p * .021 + .13).b * .6 + texture(broad, p * .063).b * .4);
		float out_ = kind.b * kind.a * 120.0;
		col = mix(col, col * vec3(.50, .62, .58), weed * smoothstep(7.0, 16.0, out_) * smoothstep(8.0, 3.5, depth) * .85);
		// The reef: pale water and a white line where the swell trips over it.
		float wob = (texture(broad, p * .011 + .7).b - .5) * 34.0;
		float reef = exp(-pow((out_ - 58.0 - wob) / 7.0, 2.0)) * smoothstep(.42, .52, texture(broad, p * .0135 + .2).b);
		col = mix(col, vec3(.06, .50, .46), reef * .65);
		// A jungle stream: clear, green-brown, over pebbles.
		col = mix(col, mix(vec3(.075, .105, .040), vec3(.020, .060, .032), smoothstep(.15, .9, depth)), creek * .92);
		// Sun dapples on the shallow bed.
		float web = abs(texture(ripples, p * .13 + flow * 1.7).b - texture(ripples, p * .13 - flow * 1.3 + .4).b);
		col += vec3(.30, .42, .30) * (1.0 - smoothstep(.0, .05, web)) * smoothstep(1.8, .25, depth) * (1.0 - creek) * .55 * (1.0 - smoothstep(20.0, 80.0, dist));
		float fres = pow(clamp(1.0 - dot(normalize(NORMAL), VIEW), 0.0, 1.0), 4.0);
		float alpha = mix(mix(.42, .96, smoothstep(.05, 1.0, depth)), mix(.30, .78, smoothstep(.05, .9, depth)), creek);
		alpha = mix(alpha, .97, smoothstep(140.0, 60.0, 200.0 - min(dist, 200.0)) * (1.0 - creek * .8));
		alpha = max(max(alpha, fres * .85), smoothstep(.6, .95, kind.r));
		// Three small waves at a time roll in along the shore, the last one a lacy edge.
		float lace = texture(ripples, p * .11 + flow * .6).b * .6 + texture(ripples, p * .37 - flow).b * .4;
		float shore = out_ + (texture(broad, p * .03).b - .5) * 2.6;
		float roll = 0.0;
		for (int k = 0; k < 3; k++) {
			float at = fract(t * .055 + float(k) / 3.0);
			float s = mix(7.6, -.6, at);
			float thick = mix(.22, .75, at);
			float front = shore - s;
			roll = max(roll, smoothstep(-.12, .06, front) * (1.0 - smoothstep(thick * .4, thick * 1.8, front)) * smoothstep(.0, .22, at) * smoothstep(1.02, .86, at));
		}
		roll *= step(.001, out_) * (1.0 - smoothstep(170.0, 300.0, dist));
		float edge = 1.0 - smoothstep(.0, .035 + .05 * lace + .02 * sin(t * .53 + lace * 4.0), clear);
		float foam = max(roll * .8 * smoothstep(.36, .52, lace + .10), edge * smoothstep(.30, .56, lace + edge * .22) * (1.0 - smoothstep(130.0, 260.0, dist))) * (1.0 - creek * .9);
		float breaker = fract(t * .07 + wob * .05);
		foam = max(foam, reef * smoothstep(.50, .60, lace + .12 * sin(out_ * .9 + t * .8)) * .75 * smoothstep(1.0, .3, breaker) * smoothstep(.0, .15, breaker));
		// Ripples where the stream runs over stones.
		foam = max(foam, creek * smoothstep(.60, .70, texture(ripples, p * vec2(.31, .23) + flow * 3.0).b) * smoothstep(.55, .12, clear) * .35);
		// Sparse whitecaps and glitter out to sea.
		float caps = smoothstep(.73, .80, texture(ripples, p * vec2(.017, .031) + flow * .7).b * .62 + r3 * .38) * smoothstep(3.0, 7.0, deep);
		caps *= smoothstep(.45, .7, texture(broad, p * .0023 + t * .0011).b) * (1.0 - smoothstep(300.0, 900.0, dist));
		foam = max(foam, caps * .3);
		ALBEDO = mix(col, vec3(.96, .99, .97), foam);
		ALPHA = clamp(max(alpha, foam), 0.0, 1.0) * smoothstep(.0, .035, clear + .004 * dist);
		// Glitter: the sun's road by day, the moon's path by night.
		vec3 away = normalize(wp - CAMERA_POSITION_WORLD);
		// Two turned, unrelated patterns, coarser far away, so no tile shows in the sun's road.
		mat2 turn = mat2(vec2(.6, .8), vec2(-.8, .6));
		float near_ = smoothstep(90.0, 25.0, dist);
		float dance = mix(texture(ripples, turn * p * .059 - flow * 1.1).b, texture(ripples, p * .41 + flow * 2.7).b, near_) * .5
			+ mix(texture(ripples, turn * turn * p * .031 + flow * 1.9).b, texture(ripples, turn * turn * p * .173 + flow * 1.9).b, near_) * .5;
		vec3 toss = vec3(dance - .5, 0.0, mix(texture(ripples, turn * p * .043 - flow).b, texture(ripples, turn * p * .137 - flow).b, near_) - .5);
		vec3 bump = normalize(vec3(toss.x * .55, 1.0, toss.z * .42));
		float toward = max(dot(reflect(away, bump), to_sun), 0.0);
		float spark = pow(toward, 140.0) * smoothstep(.47, .60, dance) * 1.5 + pow(toward, 30.0) * .10;
		EMISSION = sun_colour * spark * (1.0 - creek * .8) * .9;
		ROUGHNESS = mix(.07 + .16 * smoothstep(60.0, 600.0, dist), .9, foam);
		SPECULAR = .16;
	}
}
