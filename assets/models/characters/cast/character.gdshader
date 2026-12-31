shader_type spatial;
render_mode cull_disabled;
// One material for the whole cast. Vertex data picks the cloth:
// COLOR.rgb colour, COLOR.a style, UV cloth coordinates, UV2 (face paint, flutter), CUSTOM0 bind position + occlusion.
uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float face_layer = 17.;
uniform float army = 0.;                  // uniforms turn to flag colours with distance
uniform vec3 lining : source_color = vec3(.2,.05,.1);
instance uniform float outfit = 0.;
instance uniform float ribbon = 0.;
instance uniform float hit = 0.;
instance uniform vec3 wind = vec3(0.);
instance uniform vec2 gaze = vec2(0.);
instance uniform float dizzy = 0.;
instance uniform float day = 1.;         // how much light there is to bounce: frontier_rig.gd reads the sun
instance uniform vec4 plume : source_color = vec4(1.,1.,1.,0.);

// Optional regimental dyes. Zero alpha leaves the original cloth, including
// the rifleman's distance colours, intact on every other member of the cast.
instance uniform vec4 coat_dye : source_color = vec4(0.);
instance uniform vec4 facing_dye : source_color = vec4(0.);

varying vec3 cut;
varying float cavity;
varying flat int style;
varying float far;

// plain skin hair wool velvet brocade pinstripe leather metal sash paisley linen eye straw feather stripes lace rope satin twill embroidery wood
const float LAYER[22] = {7.,-1.,13.,0.,1.,2.,3.,4.,-1.,5.,6.,7.,-1.,8.,9.,10.,11.,12.,0.,14.,15.,16.};
const float ROUGH[22] = {.6,.50,.46,.92,.72,.55,.86,.34,.30,.85,.50,.80,.06,.62,.72,.6,.48,.42,.34,.88,.85,.55};
const float METAL[22] = {0.,0.,0.,0.,0.,0.,0.,0.,.85,0.,0.,0.,0.,0.,0.,0.,.2,.62,0.,0.,0.,0.};
const float SPEC[22] = {.4,.42,.5,.2,.25,.5,.25,.55,.6,.25,.5,.3,.7,.35,.3,.4,.5,.55,.6,.2,.3,.45};
const float RELIEF[22] = {.0002,.0,.0011,.0006,.0005,.0011,.0005,.0007,0.,.0011,.0006,.0004,0.,.0022,.0012,.0005,.0012,.0028,.0001,.0005,.0007,.0006};
const float SHEEN[22] = {0.,.10,.06,.34,.95,.12,.16,.0,0.,.14,.2,.16,0.,.05,.18,.05,.0,.0,.25,.18,.14,.0};

void vertex() {
	cut = CUSTOM0.xyz;
	cavity = CUSTOM0.w;
	style = int(COLOR.a * 255. + .5);
	// Loose hems lag sideways and ripple. UV2.y is zero on everything stitched down.
	float loose = UV2.y;
	float ripple = sin(cut.x*15. + cut.z*11. + wind.z*5.6 + cut.y*5.) + .4*sin(cut.x*31. - wind.z*7.3);
	VERTEX.x += loose * (wind.x + .3*wind.y*ripple);
	VERTEX.z += loose * wind.y * ripple;
	VERTEX.y += loose * abs(wind.x) * .30;
	// A long skirt or coat spreads over the ground instead of sinking into it.
	if (loose > 0. && VERTEX.y < .014) {
		vec2 out_way = NORMAL.xz / max(length(NORMAL.xz), .05);
		VERTEX.xz += out_way * (.014 - VERTEX.y) * .75;
		VERTEX.y = .012 + .006 * sin(cut.x*40. + cut.z*31.);
	}
	// The hat casts a thicker shadow than it is, so no slivers of sun leak onto the forehead.
	if (IN_SHADOW_PASS && cut.y > 1.74 && style > 2 && style != 12) VERTEX += NORMAL * .035;
	// Trouser legs keep clear of the coat hanging beside them.
	if (style == 6) VERTEX -= NORMAL * .022 * smoothstep(.60, .74, cut.y) * smoothstep(.09, .15, abs(cut.x));
	// Gold, braid and feathers get fatter with distance, so an army still reads at sixty metres.
	far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.)).xyz);
	if (style == 8 || style == 14 || style == 17)
		VERTEX += NORMAL * (style == 14 ? .014 : .006) * smoothstep(12., 45., far);
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
	if (coat_dye.a > .5 && style == 3) {
		// Only the blue wool and the two scarlet shades. Medal ribbons,
		// braid, leather, faces and the officer’s parrot keep their paint.
		if (COLOR.b > COLOR.r * 5.) COLOR.rgb = coat_dye.rgb;
		else if (COLOR.r > COLOR.g * 5.) COLOR.rgb = facing_dye.rgb * (COLOR.r > .35 ? 1. : .45);
	}
	if (coat_dye.a > .5 && style == 19) {
		// Dark breeches on the skirmishers, with the original twill relief.
		COLOR.rgb = mix(COLOR.rgb, coat_dye.rgb * .5, facing_dye.a);
	}
}

vec3 eye(vec2 q, vec3 iris_colour, out float wet) {
	vec2 p = q - gaze;
	float r = length(p);
	float w = fwidth(r) + .004;
	vec3 white = mix(vec3(.93,.92,.90), vec3(.72,.52,.47), smoothstep(.62,1.02,length(q))*.75);
	white *= .70 + .30*smoothstep(.75,.15,q.y);         // the upper lid's shade
	float a = atan(p.y, p.x);
	float fibre = .82 + .13*sin(a*23. + sin(a*7.)*2.) + .08*sin(a*51.);
	vec3 iris = iris_colour * fibre * mix(1.75, .62, smoothstep(.30,-.30,-p.y));
	iris = mix(iris, iris_colour*.22, smoothstep(.385,.455,r));
	iris = mix(vec3(.006), iris, smoothstep(.205-w,.215+w,r));
	vec3 c = mix(iris, white, smoothstep(.455-w,.465+w,r));
	// Knocked silly: a turning spiral instead of a pupil.
	float spiral = smoothstep(-.25,.25, sin(a*1. + length(q)*17. - TIME*5.));
	c = mix(c, mix(vec3(.90,.89,.86), vec3(.05,.035,.03), spiral * smoothstep(.95,.75,length(q))), dizzy);
	float glint = smoothstep(.105+w,.085-w,length(q-gaze*.6-vec2(-.15,.19))) + .55*smoothstep(.055+w,.04-w,length(q-gaze*.6-vec2(.16,-.15)));
	wet = glint * (1.-.6*dizzy);
	return c;
}

void fragment() {
	int s = style;
	vec3 base = COLOR.rgb;
	if (!FRONT_FACING) NORMAL = -NORMAL;
	vec3 N = normalize(NORMAL);
	float facing = clamp(abs(dot(N, VIEW)), 0., 1.);
	float edge = 1. - facing;
	float occ = smoothstep(.02, .96, cavity);
	EMISSION = vec3(0.);
	if (s == 12) {
		float wet;
		base = eye(UV, base, wet);
		EMISSION = vec3(wet * .9);
	} else {
		float layer = s == 1 ? face_layer : LAYER[s];
		if (layer >= 0.) {
			vec4 t = texture(layers, vec3(UV, layer));
			if (s == 1) {
				base = mix(base, t.rgb, UV2.x);
			} else {
				base *= t.rgb;
				if (s == 14) base = mix(base, plume.rgb * t.rgb * (.45 + .55*COLOR.r), plume.a * UV2.x);
			}
			float amount = RELIEF[s];
			float close = 1. - smoothstep(6., 16., length(VERTEX));
			if (amount > 0. && close > 0.) {
				vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
				float hx = texture(layers, vec3(UV + dFdx(UV), layer)).a - t.a;
				float hy = texture(layers, vec3(UV + dFdy(UV), layer)).a - t.a;
				vec3 r1 = cross(py, N), r2 = cross(N, px);
				float det = dot(px, r1);
				vec3 g = sign(det) * (hx*r1 + hy*r2) * amount * close;
				N = normalize(abs(det)*N - g);
				NORMAL = N;
			}
		}
	}
	float carry = army * (1. - coat_dye.a) * smoothstep(18., 60., far);
	if (carry > 0.) {
		float blue = smoothstep(1.4, 2.4, base.b / max(base.r, .004)) * step(base.g, base.b);
		float red = smoothstep(1.8, 3., base.r / max(base.g, .004)) * step(.06, base.r);
		base = mix(base, vec3(.09, .30, 1.), blue * carry);
		base = mix(base, s == 8 || s == 17 ? vec3(1., .72, .20) : vec3(1., .09, .06), (s == 8 || s == 17 ? 1. : s == 1 || s == 2 || s == 7 ? 0. : red) * carry);
	}
	float rough = ROUGH[s];
	if (!FRONT_FACING && (s == 3 || s == 4 || s == 19)) { base = lining; rough = .42; }
	// Nap catches light at the edge: velvet most, then wool.
	base = base * (1. - .28*SHEEN[s]*facing) + SHEEN[s] * pow(edge, 2.6) * (base*1.5 + .035);
	if (s == 1) {
		base = mix(base, base*vec3(1.10,.80,.74), .55*pow(edge, 2.));
		BACKLIGHT = vec3(.20,.055,.03);
	}
	if (s == 2) {                                        // combed highlights slide along the strands
		rough = .50 + .25*UV2.x;
		base += base * .30 * pow(edge, 3.);
	}
	vec3 deep = s == 1 ? vec3(.62,.36,.30) : vec3(.42,.38,.43);
	if (s != 12) base *= mix(deep, vec3(1.), occ);
	else base *= mix(.72, 1., occ);
	AO = mix(.35, 1., occ);
	AO_LIGHT_AFFECT = .18;
	if (s == 1) {                                        // under the hat, where shadow maps let slivers of sun through
		float brow = smoothstep(1.715, 1.745, cut.y);
		AO = mix(AO, smoothstep(.30, .95, cavity), brow);
		AO_LIGHT_AFFECT = mix(.18, .95, brow);
	}
	if (outfit < -.5) {
		// Broad striped cotton shorts and a bare crown above the hair fringe.
		if (cut.y > .30 && cut.y < .95 && s != 1 && s != 7 && s != 8) {
			base = cut.y > .665 ? mix(vec3(.94,.93,.81),vec3(.78,.085,.045),step(.5,fract(cut.x*21.0))) : vec3(.66,.34,.18);
		}
		if (s == 2 && cut.y > 1.74 && cut.z < .10) base = vec3(.65,.32,.17);
	}
	if (outfit > .5 && cut.y < 1.5 && (s == 3 || s == 5 || s == 6 || s == 11)) base = mix(base,vec3(.02,.46,.39),.73);
	if (ribbon > .5 && cut.y > 1.71 && s != 1 && s != 2 && s != 12) base = mix(base,vec3(1.,.59,.03),.85);
	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = METAL[s] * (1. - .8*carry);
	SPECULAR = s == 2 ? .34 - .28*edge : SPEC[s];         // keep the sky from frosting dark hair at its rim
	// Light bounced off the sky and the ground, so nobody turns into a black cut-out in the shade: faces stay
	// soft, hair keeps its locks, wool keeps its colour, and colours carry far.
	float sky = .55 + .45 * (INV_VIEW_MATRIX * vec4(N, 0.)).y;
	float bounce = s == 1 ? .10 : s == 2 ? .52 : s == 3 || s == 5 ? .47 : s == 4 ? .40 : .20;
	vec3 fill = mix(base, vec3(dot(base, vec3(.3, .6, .1)) * 1.9), s == 1 ? 0. : s == 2 ? .10 : .24);
	EMISSION += fill * day * (bounce * (.35 + .65*sky) * mix(.55, 1., occ) + .24 * smoothstep(12., 60., far));
	if (s == 2) EMISSION += day * (base*.75 + .012) * pow(edge, 1.6) * (.4 + .6*occ);
	EMISSION += vec3(1.,.62,.22) * hit * (.10 + .75*pow(edge, 1.6));
}
