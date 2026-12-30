shader_type spatial;
render_mode cull_disabled;
// One material for the whole cast. Vertex data picks the cloth:
// COLOR.rgb colour, COLOR.a style, UV cloth coordinates, UV2 (face paint, flutter), CUSTOM0 bind position + occlusion.
uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float face_layer = 17.;
uniform float army = 0.;                  // uniforms turn to flag colours with distance
uniform vec3 lining : source_color = vec3(.2,.05,.1);
instance uniform vec4 livery : source_color = vec4(0.);
instance uniform float palette = 0.;     // stable casting choice, unchanged by promotions
instance uniform float portrait = 0.;    // 0: world, 1: portraits, 2: rival leaders
instance uniform float outfit = 0.;
instance uniform float ribbon = 0.;
instance uniform float hit = 0.;
instance uniform vec3 wind = vec3(0.);
instance uniform vec2 gaze = vec2(0.);
instance uniform float dizzy = 0.;
instance uniform float day = 1.;         // how much light there is to bounce: frontier_rig.gd reads the sun
instance uniform vec4 plume : source_color = vec4(1.,1.,1.,0.);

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

// Artists' swatches are linear multipliers of the existing painted maps.
// A zero palette leaves the signature cast and all story actors untouched.
const vec3 SKIN[7] = {
	vec3(1.), vec3(.52,.51,.53), vec3(1.19,1.42,1.44), vec3(.78,.79,.73),
	vec3(1.04,1.15,1.34), vec3(.67,.59,.65), vec3(.90,1.,1.02)
};
const vec3 HAIR[7] = {
	vec3(1.), vec3(.39,.45,.63), vec3(2.14,1.34,.87), vec3(1.95,3.2,4.21),
	vec3(.59,.44,.56), vec3(1.14,1.32,1.64), vec3(1.77,1.67,1.33)
};
const vec3 EYES[7] = {
	vec3(1.), vec3(.59,.72,.92), vec3(.74,1.93,1.69), vec3(1.21,1.23,.98),
	vec3(.48,1.45,3.15), vec3(.91,.90,.96), vec3(.80,1.12,.91)
};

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
	// Round the tip and sides of the chin without changing the lip rig.
	if (style == 1 && face_layer >= 21. && face_layer != 22. && cut.z > .018) {
		float chin = smoothstep(1.494,1.530,cut.y)*(1.-smoothstep(1.532,1.57,cut.y));
		chin *= smoothstep(.018,.052,cut.z)*(1.-smoothstep(.045,.089,abs(cut.x)));
		VERTEX += NORMAL * (.008 * chin);
	}
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
	int variant = int(clamp(palette,0.,6.));
	if (style == 2) COLOR.rgb *= HAIR[variant];
	if (style == 12) COLOR.rgb *= EYES[variant];
}

// The eye mesh is turned out six hundredths of a radian. Bring the gaze
// back together and place the iris just under the upper lid at rest.
vec3 eye(vec2 q, vec3 pigment, out vec3 reflection) {
	vec2 p = q - gaze + vec2(.092 * sign(cut.x), -.055);
	float r = length(p);
	float footprint = fwidth(r);
	float w = clamp(footprint * .57, .006, .16);
	float a = atan(p.y, p.x);
	float lid = smoothstep(-.23,.51,q.y+.35*q.x*q.x);
	vec3 white = mix(vec3(.79,.79,.73), vec3(.50,.31,.28), smoothstep(.47,.95,length(q)));
	white *= mix(vec3(1.),vec3(.39,.39,.45),lid);
	float fibre = 1. + (.15*sin(a*23. + sin(a*7.)*2.) + .08*sin(a*51.))*(1.-smoothstep(.02,.09,w));
	vec3 brown = min(pigment*vec3(1.75,1.87,1.70),vec3(.18,.109,.114));
	if (portrait > 1.5 && face_layer == 24.) brown = vec3(.11,.088,.029);
	vec3 iris = brown * fibre * mix(2.25,.29,smoothstep(-.43,.32,p.y));
	iris = mix(iris, pigment*.21, smoothstep(.46,.62,r));
	iris = mix(vec3(.006,.0025,.006),iris,smoothstep(.34-w,.37+w,r));
	vec3 c = mix(iris,white,smoothstep(.603-w,.63+w,r));
	c *= 1. + .18*(1.-smoothstep(-.62,.04,p.y));
	// The iris catches the cool sky at the top and a warm bounce below.
	float dome = 1.-smoothstep(.49,.66,r);
	float glint = 1.-smoothstep(.10-w,.12+w,length(p-vec2(-.21,.19)));
	float pin = 1.-smoothstep(.04-w,.053+w,length(p-vec2(.25,-.24)));
	vec3 sky = vec3(.087,.125,.17)*smoothstep(.05,.46,p.y-.3*p.x*p.x)*dome;
	reflection = (vec3(1.,.95,.86)*glint*1.46 + vec3(.87,.96,1.)*pin*.83 + sky)*(1.-.75*dizzy);
	// Suppress sparkling pixels once an eye occupies just a few pixels in overhead view.
	reflection *= (1.-smoothstep(.32,.94,footprint))*mix(.36,1.,smoothstep(.1,.72,day));
	if (dizzy>0.) {
		float spiral = smoothstep(-.25,.25,sin(a + length(q)*17. - TIME*5.));
		c = mix(c,mix(vec3(.90,.89,.86),vec3(.05,.035,.03),spiral*(1.-smoothstep(.75,.95,length(q)))),dizzy);
	}
	return c;
}

// Woven accents follow bind coordinates, so the pattern stretches with a
// gesturing sleeve. Reduce to its average tone below textile scale.
vec3 weave(vec3 dye, vec3 bind_pos, int cloth) {
	vec2 coord = vec2(bind_pos.x + .32 * bind_pos.z, bind_pos.y);
	float thread = 1.-smoothstep(.0015,.006,length(fwidth(coord)));
	float detail = 1.-smoothstep(.007,.022,length(fwidth(coord)));
	float warp = sin(coord.y*1030.+sin(coord.x*59.))*sin(coord.x*574.);
	vec3 tint = dye * (1.+.07*thread*warp);
	if (face_layer==22. && cloth==19) {
		// A subtle herringbone on the banker's waistcoat.
		float fold = abs(fract(coord.x*38.)-.5);
		float line = cos((coord.y*57.+fold*.9)*6.283);
		tint *= 1.+.085*line*detail;
	} else if (face_layer==21. && cloth==11) {
		vec2 cell = abs(fract(coord*21.)-.5);
		float point = 1.-smoothstep(.045,.14,abs(cell.x+cell.y-.25));
		tint *= 1.+.14*detail*(point-.20);
	} else if (face_layer==24.) {
		// Two-tone leafy print on the grower's headwrap and dress.
		vec2 sprig = fract(coord*17.+vec2(floor(coord.y*17.)*.5,0.))-.5;
		float leaf = length(vec2(abs(sprig.x)-.15,(sprig.y-abs(sprig.x)*.52+.07)*1.8));
		tint *= 1. + detail*.24*(.74-smoothstep(.12,.21,leaf));
	}
	return tint;
}

// Soft contact underneath the necklaces and cravat. The arc follows
// cast_details.collar() in bind space, attached to the same chest joint.
float collar_shade(vec3 anchor, float front, float drop, float width) {
	float span = abs(anchor.x)/width;
	float arc = .63662*asin(min(.999,span));
	float height = front + drop*arc*arc;
	return (1.-smoothstep(.91,1.1,span)) * (1.-smoothstep(.002,.028,abs(anchor.y-height+.009)));
}

void fragment() {
	int s = style;
	vec3 base = COLOR.rgb;
	if (!FRONT_FACING) NORMAL = -NORMAL;
	vec3 N = normalize(NORMAL);
	bool smile = s == 18 && cut.y > 1.52 && cut.y < 1.66 && abs(cut.x) < .06 && cut.z > .01;
	float facing = clamp(abs(dot(N, VIEW)), 0., 1.);
	float edge = 1. - facing;
	float occ = smoothstep(.02, .96, cavity);
	EMISSION = vec3(0.);
	if (s == 12) {
		vec3 wet;
		base = eye(UV, base, wet);
		EMISSION = wet;
	} else {
		float layer = s == 1 ? face_layer : LAYER[s];
		if (layer >= 0. && !smile) {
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
	float carry = army * smoothstep(18., 60., far);
	if (carry > 0.) {
		float blue = smoothstep(1.4, 2.4, base.b / max(base.r, .004)) * step(base.g, base.b);
		float red = smoothstep(1.8, 3., base.r / max(base.g, .004)) * step(.06, base.r);
		base = mix(base, vec3(.09, .30, 1.), blue * carry);
		base = mix(base, s == 8 || s == 17 ? vec3(1., .72, .20) : vec3(1., .09, .06), (s == 8 || s == 17 ? 1. : s == 1 || s == 2 || s == 7 ? 0. : red) * carry);
	}
	float rough = ROUGH[s];
	// Teeth and the tongue share satin's material slot. Keep fabric dye and
	// weave off enamel and soften the contrast between individual incisors.
	if (smile) {
		float enamel = smoothstep(.17,.32,COLOR.g);
		occ = mix(occ,.81,enamel*.94);
		base = mix(vec3(.30,.043,.047),mix(vec3(.685,.63,.55),COLOR.rgb,.02),enamel);
		float edge_of_mouth = smoothstep(.008,.04,abs(cut.x));
		base *= 1. - .39*edge_of_mouth;
		if (face_layer >= 21.) {
			float corner = smoothstep(.022,.034,abs(cut.x));
			base = mix(base,vec3(.28,.061,.038),corner*.80);
		}
		// Diffuse the little ridges on each tooth into one curve.
		vec3 front = normalize(vec3(cut.x*7.,-.08,1.));
		NORMAL = normalize(mix(N,front,.72*min(1.,portrait)*enamel));
		rough = .58;
	}
	if (s == 12) rough = .34;
	if (!FRONT_FACING && (s == 3 || s == 4 || s == 19)) { base = lining; rough = .42; }
	// Nap catches light at the edge: velvet most, then wool.
	if (!smile) base = base * (1. - .28*SHEEN[s]*facing) + SHEEN[s] * pow(edge, 2.6) * (base*1.5 + .035);
	if (s == 1) {
		// Broad warm terminators and a softer specular lobe on skin.
		rough = .63;
		base *= vec3(.93,.985,1.09)*SKIN[int(clamp(palette,0.,6.))];
		// Overlapping hand and cuff meshes need a soft transition.
		if (cut.y>.84 && cut.y<1.02 && abs(cut.x)>.18) {
			float wrist = 1.-smoothstep(.025,.08,abs(cut.y-.94));
			occ = mix(occ,.96,.88*wrist);
		}
		base = mix(base, base*vec3(1.16,.85,.82), .60*edge*edge);
		BACKLIGHT = vec3(.12,.039,.029);
		if (cut.y>1.5 && cut.z>.018 && far<8.) {
			vec2 p = vec2(abs(cut.x),cut.y);
			float detail = 1.-smoothstep(5.,8.,far);
			float cheek = (1.-smoothstep(.0,1.,length((p-vec2(.063,1.637))/vec2(.038,.028))))*detail;
			float nose = smoothstep(.118,.155,cut.z)*detail;
			vec3 blush = vec3(1.12,.72,.70);
			base *= mix(vec3(1.), blush, .65*cheek + .45*nose);
			// Keep the lid socket shaded even when the key is straight on.
			float socket = (1.-smoothstep(.028,.053,length(p-vec2(.046,1.687))))*detail;
			float upper = smoothstep(1.681,1.710,p.y);
			float lower = socket*(1.-upper);
			if (face_layer==25.) lower = min(1.,lower*1.42);
			// Soft reflected color at the apex of a closed smile.
			float corner = 1.-smoothstep(.003,.011,length(p-vec2(.037,1.584)));
			occ = mix(occ,.72,.50*corner*detail);
			occ = mix(occ,1.,.67*lower);
			base *= mix(vec3(1.),vec3(.89,.78,.75),upper*socket);
			EMISSION += vec3(.84,.96,1.) * base * lower * .15 * day;
			if ((portrait > 1.5 && face_layer == 21.) || palette == 2. || palette == 6.) {
				// A few sun freckles across the cheeks.
				vec2 cell = (cut.xy+vec2(cut.z*.26,cut.x*.20))*96.;
				vec2 tile = floor(cell);
				float jitter = fract(dot(tile,vec2(.4281,.7983)));
				float spot = length(fract(cell)-vec2(.18+jitter*.64,.49+.25*sin(jitter*10.)));
				float width = fwidth(spot);
				spot = 1.-smoothstep(.08-width*.5,.21+width*.5,spot);
				base *= 1.-.32*spot*cheek*smoothstep(.12,.79,jitter)*(1.-smoothstep(.22,.69,width));
			}
			if ((portrait > 1.5 && face_layer == 24.) || palette == 4.) {
				float d = length(cut.xy-vec2(.062,1.612));
				base *= 1.-.55*(1.-smoothstep(.001,.0028,d))*detail;
			}
		}
	}
	if (s == 1 && portrait>.5) {
		// Refine the contact under the chin, above the collar, and where
		// warm bounced sunlight transitions into shadow beneath a brim.
		float throat = smoothstep(1.416,1.484,cut.y)*(1.-smoothstep(1.505,1.562,cut.y));
		throat *= (1.-smoothstep(.025,.097,abs(cut.x)))*(1.-smoothstep(.023,.075,cut.z));
		base *= mix(vec3(1.),vec3(.60,.43,.40),throat);
		if (face_layer<=23.) {
			float brim = smoothstep(1.678,1.77,cut.y);
			base *= mix(vec3(1.),vec3(.68,.65,.70),brim);
		}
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
	if (livery.a > 0. && !smile && (s == 3 || s == 4 || s == 5 || s == 6 || s == 11 || s == 18 || s == 19)) {
		float value = dot(base,vec3(.3,.6,.1));
		vec3 dye = livery.rgb * (.45+value);
		float weight = livery.a;
		// Leaders have separately dyed linings, aprons and waistcoats.
		if (portrait > 1.5) {
			if (face_layer == 22.) {
				dye = (s == 11 ? vec3(.56,.513,.423) : vec3(.34,.137,.043))*(.32+value);
				weight = s == 11 ? .84 : .60;
			}
			if (face_layer == 24.) {
				dye = (s == 11 ? vec3(.012,.255,.244) : vec3(.007,.122,.117))*(.48+value);
				weight = .99;
			}
		}
		base = mix(base,dye,weight);
		if (portrait>1.5 && (s==11 || s==19)) base=weave(base, cut, s);
	}
	if (portrait > 1.5 && cut.y > 1.31 && cut.y < 1.53 && cut.z > .01) {
		float shade = 0.;
		if (face_layer == 21.) {
			shade = .32*collar_shade(cut,1.455,.035,.118);
			shade += .19*(1.-smoothstep(.012,.029,length(cut.xy-vec2(.004,1.434))));
		} else if (face_layer == 22.) {
			float dist = length((cut.xy-vec2(.004,1.424))/vec2(.084,.043));
			shade = .54*(1.-smoothstep(.51,1.1,dist));
		} else if (face_layer == 24.) {
			shade = .35*collar_shade(cut,1.416,.069,.139);
			shade = max(shade,.38*collar_shade(cut,1.375,.106,.147));
			shade += .27*(1.-smoothstep(.018,.048,length(cut.xy-vec2(-.10,1.338))));
		}
		base *= 1.-shade*smoothstep(.01,.045,cut.z);
	}
	if (outfit < -.5) {
		// Broad striped cotton shorts and a bare crown above the hair fringe.
		if (cut.y > .30 && cut.y < .95 && s != 1 && s != 7 && s != 8) {
			base = cut.y > .665 ? mix(vec3(.94,.93,.81),vec3(.78,.085,.045),step(.5,fract(cut.x*21.0))) : vec3(.66,.34,.18);
		}
		if (s == 2 && cut.y > 1.74 && cut.z < .10) base = vec3(.65,.32,.17);
	}
	if (outfit > .5 && cut.y < 1.5 && (s == 3 || s == 5 || s == 6 || s == 11)) base = mix(base,vec3(.02,.46,.39),.73);
	if (ribbon > .5 && cut.y > 1.71 && s != 0 && s != 1 && s != 2 && s != 12) base = mix(base,vec3(1.,.59,.03),.85);
	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = METAL[s] * (1. - .8*carry);
	SPECULAR = s == 2 ? .34 - .28*edge : s == 12 ? .08 : s == 1 ? .29 : SPEC[s];         // keep the sky from frosting dark hair at its rim
	// Light bounced off the sky and the ground, so nobody turns into a black cut-out in the shade: faces stay
	// soft, hair keeps its locks, wool keeps its colour, and colours carry far.
	float sky = .55 + .45 * (INV_VIEW_MATRIX * vec4(N, 0.)).y;
	float bounce = s == 1 ? .10 : s == 2 ? .52 : s == 3 || s == 5 ? .47 : s == 4 ? .40 : .20;
	vec3 fill = mix(base, vec3(dot(base, vec3(.3, .6, .1)) * 1.9), s == 1 ? 0. : s == 2 ? .10 : .24);
	EMISSION += fill * day * (bounce * (.35 + .65*sky) * mix(.55, 1., occ) + .24 * smoothstep(12., 60., far));
	if (s == 2) EMISSION += day * (base*.75 + .012) * pow(edge, 1.6) * (.4 + .6*occ);
	EMISSION += vec3(1.,.62,.22) * hit * (.10 + .75*pow(edge, 1.6));
}
