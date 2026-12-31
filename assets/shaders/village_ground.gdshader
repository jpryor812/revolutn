shader_type spatial;
render_mode cull_disabled;
// Grass, red earth, sand, plaza stones and mossy rock. Three jobs, one shader:
//   detailed: the village's own ground (painted masks + vertex kinds)
//   stone:    boulders
//   neither:  land beyond the village, seen only as jungle canopy in the distance
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sett_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D canopy_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D height_a : filter_linear_mipmap, repeat_enable; // grass, earth, sand
uniform sampler2D height_b : filter_linear_mipmap, repeat_enable; // sett, rock, broad noise
uniform sampler2D masks : filter_linear, repeat_disable; // path, plaza, field, shade
uniform sampler2D masks2 : filter_linear, repeat_disable; // dry crown, damp shade, flower drifts, wheel ruts
uniform sampler2D council_mask : hint_default_black, filter_linear, repeat_disable;
uniform vec4 council_rect = vec4(0.);
uniform vec3 port = vec3(0.0);
uniform vec4 mask_area = vec4(0.0, 0.0, 1.0, 1.0);
// The part of the painted field that is tilled now (world x0, z0, x1, z1): the starting patch,
// or the whole field once it is expanded. Outside it the field stays grass.
uniform vec3 partial_lane = vec3(0.0);
uniform vec4 field_rect = vec4(-1e5, -1e5, 1e5, 1e5);
uniform bool detailed = false;
uniform bool stone = false;
#include "res://assets/shaders/village_clouds.gdshaderinc"
varying vec3 wp;
varying vec3 wn;
varying vec4 kind;
// Match the river and ridge of island.gd, blended over entire slopes.
// Per-vertex weights keep the climate transition out of the fragment loop.
varying vec4 climate; // dry grass, wet canopy, cool highland, exposed range
varying vec3 lowland; // river silt, cultivated valley, coastal grass
varying vec2 route_valid;
void vertex(){
	route_valid=1.-smoothstep(vec2(6.),vec2(10.),abs(UV2));
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	kind = COLOR;
	climate = vec4(0.0);
	lowland = vec3(0.);
	if ((detailed || stone) && port.z == 0.0) {
		float inland = smoothstep(210.,370.,abs(wp.x)) + 1. - smoothstep(-700.,-480.,wp.z);
		float shore = max(smoothstep(135.,205.,wp.z),1.-smoothstep(-1860.,-1770.,wp.z));
		float outer = min(1.,inland);
		inland = outer*(1.-shore);
		float channel = abs(wp.x+618.-73.*sin(wp.z*.008)-43.*cos(wp.z*.016));
		float ridge = wp.z+1220.-126.*sin(wp.x*.005)-52.*cos(wp.x*.008);
		float reach = smoothstep(-1650.,-1590.,wp.z);
		float humid = (1.-smoothstep(22.,60.,channel))*reach;
		float high = max(1.-smoothstep(135.,270.,ridge),1.-smoothstep(-1010.,-885.,wp.z));
		float west = 1.-smoothstep(-430.,-280.,wp.x-90.*sin(wp.z*.012));
		float dry = west*smoothstep(97.,149.,channel)*(1.-high);
		float jungle = max(smoothstep(176.,322.,wp.x-78.*sin(wp.z*.008)),
			1.-smoothstep(-614.,-460.,wp.z-75.*cos(wp.x*.014)))*(1.-high)*(1.-west);
		float rock = (1.-smoothstep(105.,225.,abs(ridge)))*smoothstep(26.,64.,wp.y)*smoothstep(45.,112.,channel);
		climate = inland * vec4(dry,max(jungle,humid),high*(1.-humid),rock);
		float bank = reach*(1.-smoothstep(8.,18.,channel));
		float farms = (1.-high)*(1.-humid)*(1.-dry)*(1.-jungle);
		lowland = vec3(bank*inland,farms*inland,shore*outer);
	}
}
float broad(vec2 p){ return texture(height_b, p).b; }
// Jungle seen from above or far off, painted on from whichever side the slope faces.
vec3 canopy(vec3 q, vec3 n, float dist){
	vec3 above = texture(canopy_tex, q.xz * .0135).rgb;
	vec3 side = texture(canopy_tex, (abs(n.x) > abs(n.z) ? q.zy : q.xy) * .0135 + .37).rgb;
	vec3 col = mix(side, above, smoothstep(.40, .72, n.y));
	col = mix(col, vec3(.035, .125, .035), .38);
	float big = texture(height_b, q.xz * .0047).b;
	return col * mix(vec3(.40, .52, .50), vec3(.80, .78, .60), smoothstep(.3, .7, big));
}
void fragment(){
	vec3 n = normalize(wn);
	vec2 p = wp.xz;
	if (port.z != 0.0) p = (p - port.xy) * port.z + vec2(0.0,-20.0);
	float dist = length(VERTEX);
	float macro = broad(p * .011);
	float mid = broad(p * .063 + .3);
	vec3 base;
	vec3 grad = vec3(0.0);
	float rough = .92;
	if (stone) {
		vec3 w = pow(abs(n), vec3(5.0)); w /= w.x + w.y + w.z;
		vec3 q = wp * .33;
		base = texture(rock_tex, q.zy).rgb * w.x + texture(rock_tex, q.xz).rgb * w.y + texture(rock_tex, q.xy).rgb * w.z;
		vec3 fine = texture(rock_tex, q.zy * 2.3 + .4).rgb * w.x + texture(rock_tex, q.xz * 2.3 + .4).rgb * w.y + texture(rock_tex, q.xy * 2.3 + .4).rgb * w.z;
		base = mix(base, fine, .45) * vec3(1.12, 1.06, .96);
		base *= mix(.62, 1.12, smoothstep(-.4, .75, n.y));
		// Thin weathered ledges follow the bedding through a whole outcrop.
		// Short, interrupted veins stay on exposed faces, below the moss line.
		float relief = texture(height_b, q.zy).g * w.x + texture(height_b, q.xz).g * w.y
			+ texture(height_b, q.xy).g * w.z;
		float bed = wp.y + dot(wp.xz, vec2(.14,-.065)) + .48*mid + .19*relief;
		float layer = broad(vec2(dot(p,vec2(.17,.07)),bed*1.42));
		float vein = smoothstep(.63,.76,layer) * smoothstep(.36,.60,relief);
		base *= mix(vec3(.71,.77,.87),vec3(1.21,1.05,.88),smoothstep(.24,.71,layer));
		base += vec3(.14,.105,.065)*vein;
		float moss = smoothstep(.48,.81,n.y + (broad(p*.31)-.5)*1.28 + (relief-.5)*.80);
		moss *= 1.0 - .83*max(climate.x,climate.w);
		vec3 green = texture(grass_tex, p*.55).rgb * mix(vec3(.58,.77,.53),vec3(1.24,1.12,.60),mid);
		base = mix(base,green,moss*.86);
		// Reconstruct the rock surface gradient in the world-space tangent plane.
		vec3 dx = dFdx(wp), dy = dFdy(wp);
		vec3 tx = cross(dy,n), ty = cross(n,dx);
		float det = dot(dx,tx);
		float h = .033*relief + .014*layer + .008*vein + .012*moss;
		grad = -(dFdx(h)*tx + dFdy(h)*ty) * sign(det) / max(abs(det), .000001);
		grad *= (1.-smoothstep(12.,44.,dist)) / max(1.,length(grad)*2.);
		rough = mix(.78,.98,moss);

	} else if (!detailed) {
		base = canopy(wp, n, dist);
		rough = 1.0;
	} else {
		vec2 uv = p * .26;
		vec2 uv2 = mat2(vec2(.8, .6), vec2(-.6, .8)) * p * .121 + .31;
		vec4 m = vec4(kind.a, 0.0, 0.0, 0.0);
		vec2 mu = (p - mask_area.xy) / mask_area.zw;
		float mu_in = 0.0;
		vec4 m2 = vec4(0.0, smoothstep(.2, .9, kind.b), 0.0, 0.0);
		if (all(greaterThan(mu, vec2(0.0))) && all(lessThan(mu, vec2(1.0)))) {
			// Fade into the painted masks over their outer 12 m, so their border never shows.
			vec2 rim = min(mu, 1.0 - mu) * mask_area.zw;
			mu_in = smoothstep(0.0, 12.0, min(rim.x, rim.y) + (mid - .5) * 4.0);
			m = mix(m, texture(masks, mu), mu_in); m2 = mix(m2, texture(masks2, mu), mu_in);
		}
		if ((abs(p.x)>445.0 || p.y < -540.) && port.z==0.) {
			vec2 lanes=abs(UV2)+12.*(1.-route_valid);
			float lane = min(lanes.x,lanes.y);
			m.r = max(m.r,1.-smoothstep(1.5,3.45,lane+(mid-.5)*.55));
		}
		if (council_rect.z > 0. && port.z == 0.) {
			float traffic = texture(council_mask,(p-council_rect.xy)/council_rect.zw).r;
			m.r = max(m.r,min(1.,traffic*1.28));
			m.g = max(m.g,smoothstep(.78,.99,traffic+.11*(mid-.5)));
		}
		float away = smoothstep(60.0, 120.0, dist) * smoothstep(.35, .95, kind.b) * (1.0 - smoothstep(.05, .5, m.r)) * (1.0 - step(.001, mu_in) * smoothstep(38.0, 24.0, abs(p.x)) * step(60.0, p.y));
		// Only fetch the paints this spot can show: the ground fills the screen.
		float wild = max(kind.b,climate.y*.84) * smoothstep(.32, .6, macro * .5 + mid * .6);
		bool dirty = m.r > .02 || m.b > .02 || wild > .02 || m2.g > .05 || lowland.x > .02;
		vec3 hs = texture(height_a, uv).rgb;
		// Grass: two rotated scales, sunny and shaded patches, worn thin toward paths.
		vec3 grass = mix(texture(grass_tex, uv).rgb, texture(grass_tex, uv2).rgb, .42);
		float blade = hs.r;
		grass *= mix(vec3(.58, .64, .50), vec3(1.0, .95, .64), smoothstep(.25, .75, mid * .65 + macro * .35));
		float gl = dot(grass, vec3(.3, .59, .11));
		grass = mix(vec3(gl), grass, .66);
		// Dry and straw-pale on the sunny crown, dark and damp with leaf litter under trees,
		// clover and small flowers in drifts.
		float dry = smoothstep(.30, .72, m2.r + (mid - .5) * .5 + (blade - .5) * .35);
		grass = mix(grass, gl * vec3(1.72, 1.50, .62), dry * .72);
		float clover = smoothstep(.40, .62, m2.b + (mid - .5) * .4);
		vec2 cq = p * .95;
		float cn = texture(height_b, cq).b;
		grass = mix(grass, gl * vec3(.62, 1.02, .46) * mix(.65, 1.25, cn), clover * (1.0 - dry * .6) * .75);
		// Small flowers, one at most in each 22 cm square, thicker where the clover is.
		vec2 cell = floor(uv2 * 37.0), in_cell = fract(uv2 * 37.0) - .5;
		vec3 dice = fract(sin(vec3(dot(cell, vec2(12.99, 78.23)), dot(cell, vec2(39.35, 11.14)), dot(cell, vec2(73.16, 52.24)))) * 43758.5453);
		float bloom = step(.80, dice.x + clover * .12 + (mid - .5) * .30) * smoothstep(.20, .13, length(in_cell - (dice.yz - .5) * .55)) * smoothstep(.2, .7, clover);
		float damp = smoothstep(.25, .8, m2.g + (mid - .5) * .5);
		grass *= mix(vec3(1.0), vec3(.58, .66, .62), damp);
		base = grass;
		float path = 0.0;
		float field = 0.0;
		if (dirty) {
			vec3 earth = mix(texture(earth_tex, uv * .8).rgb, texture(earth_tex, uv2 * .7).rgb, .4) * mix(.50, .74, mid) * vec3(.96, 1.10, 1.12);
			// Jungle floor: dark leaf litter and roots under the trees.
			vec3 litter = mix(earth * vec3(.34, .40, .30), grass * vec3(.46, .60, .42), smoothstep(.3, .62, mid + (hs.r - .5) * .5));
			base = mix(base, litter, wild * .85);
			// Flood deposits left in broken scallops at the reed line.
			float silt = smoothstep(.21,.85,lowland.x+.36*(mid-.5)+.22*(hs.g-.5));
			base = mix(base,earth*vec3(.45,.60,.62),silt*.87);
			// Brown leaves lie in patches under the village's own trees.
			float fallen = smoothstep(.52, .62, mid * .4 + macro * .2 + hs.g * .25 + damp * .35) * damp * (1.0 - wild);
			base = mix(base, earth * vec3(.62, .60, .48), fallen * .6);
			// Paths: grass blades win at the edges, so the border is ragged, not a smear.
			// and a fringe of pebbles and bare crumbs lies along them.
			float crumb = texture(height_b, p * .83).g;
			float edge = m.r + (mid - .5) * .75 * (1.0 - abs(m.r * 2.0 - 1.0)) + (.5 - hs.r) * .85 * (1.0 - m.r) * step(.02, m.r);
			path = smoothstep(.45, .55, edge) * step(.02, m.r);
			float trodden = smoothstep(.18, .5, m.r + (mid - .5) * .5) * smoothstep(.65, .35, blade);
			base = mix(base, mix(base, earth * .9, .55), trodden);
			float pale = texture(height_b, p * .10 + .6).b;
			earth *= mix(vec3(.80, .80, .84), vec3(1.16, 1.10, .98), smoothstep(.3, .7, pale));
			base = mix(base, earth, path);
			float fringe = path * smoothstep(1.0, .55, m.r) + (1.0 - path) * smoothstep(.10, .40, m.r) * .8;
			float stones = smoothstep(.56, .64, crumb + fringe * .14 - .10);
			base = mix(base, texture(rock_tex, p * .9).rgb * vec3(1.15, 1.0, .84), stones * fringe * .9);
			base *= 1.0 - m2.a * .30 * path;
			// Wheel ruts and a grassy crown down the middle of the north road.
			float north = (1.0 - smoothstep(-34.0, -18.0, wp.z)) * path;
			// Ignore interpolated offsets across the ends of road segments,
			// just as for the path mask above.
			vec2 tracks = abs(UV2 + vec2(.18*(macro-.5),.15*(mid-.5))) + 12.*(1.-route_valid);
			float lane = min(tracks.x,tracks.y);
			float rut = 1.0 - smoothstep(.055, .21, abs(lane-.82) + (crumb-.5)*.09);
			float crown = (1.0 - smoothstep(.04,.58,lane)) * smoothstep(.24,.72,mid+.2*(hs.r-.5));
			base = mix(base, grass, crown*north*.54);
			base *= 1.0 - (.18+.25*mid)*rut*north;
			base += vec3(.038,.024,.011)*north*(1.0-smoothstep(.0,.10,abs(lane-1.05)))*crumb;
			// Rain darkens the clay first in the wheel tracks. The drier
			// shoulder stays legible through the canopy's moving shadows.
			float mud = climate.y*north*(.28+.38*macro+.32*rut);
			base *= mix(vec3(1.),vec3(.54,.68,.80),mud);
			// Field soil: dark, rich, turned earth.
			field = smoothstep(.4, .6, m.b + (hs.g - .5) * .35 + (mid - .5) * .2);
			vec2 ragged = p + (vec2(mid, hs.g) - .5) * 1.1;
			field *= step(field_rect.x, ragged.x) * step(ragged.x, field_rect.z) * step(field_rect.y, ragged.y) * step(ragged.y, field_rect.w);
			if (ragged.x > partial_lane.x && ragged.x < partial_lane.y && ragged.y < partial_lane.z) field = 0.0;
			vec3 soil = earth * vec3(.46, .50, .56);
			// Use village_layout.FIELD_ROWS in local field space, including mirrored ports.
			float lane_ = cos((p.x - 6.0 + (mid - .5) * .42) * 1.570796);
			soil *= mix(.66, 1.22, smoothstep(-.95, .55, lane_)) * (1.0 + .10 * sin((p.x + mid * .25) * 19.0) * (1.0 - smoothstep(15.0, 45.0, dist)));
			// Straw-coloured mulch of old leaves in a band along each row.
			float mulch = smoothstep(.50, .62, texture(height_b, p * vec2(1.3, .55)).g * .6 + hs.g * .4) * smoothstep(-.1, .7, lane_);
			soil = mix(soil, vec3(.36, .25, .12) * mix(.7, 1.2, hs.r), mulch * .75);
			base = mix(base, soil, field);
		}
		base *= mix(1.0, .62, kind.b);
		if (bloom > 0.0 && dist < 60.0) {
			vec3 tint_ = mix(vec3(.85, .80, .62), mix(vec3(.80, .34, .42), vec3(.86, .62, .08), step(.5, macro)), step(.45, dice.y));
			base = mix(base, tint_, bloom * (1.0 - path) * (1.0 - field) * smoothstep(60.0, 22.0, dist));
		}
		// Sand, with a scalloped grass line.
		float beach = 0.0;
		if (kind.g > .02) {
			vec3 sand = mix(texture(sand_tex, uv * .7).rgb, texture(sand_tex, uv2 * .6).rgb, .35) * mix(.74, .84, mid);
			beach = smoothstep(.36, .62, kind.g + (hs.r - .5) * -.42 * (1.0 - kind.g) + (mid - .5) * .35) * (1.0 - path * .72);
			base = mix(base, sand, beach);
		}
		// Plaza setts with earth and grass coming up between the stones at the rim.
		float sett = 0.0;
		float sh = 0.0;
		vec2 su = p * .30;
		if (m.g > .02) {
			sh = texture(height_b, su).r;
			sett = smoothstep(.42, .60, m.g + (sh - .55) * .55 * (1.0 - m.g * .55));
			base = mix(base, texture(sett_tex, su).rgb * mix(.68, .84, mid), sett);
		}
		float wet = smoothstep(.25, .85, kind.r);
		base *= mix(vec3(1.0), vec3(.60, .60, .62), wet);
		rough = mix(.93, .42, wet);
		base *= mix(1.0, .55, m.a);
		// Mesh-free relief for nearby ground, from the matching height maps.
		float near = 1.0 - smoothstep(10.0, 30.0, dist);
		if (near > 0.0) {
			const float e = .004;
			vec3 hx = texture(height_a, uv + vec2(e, 0.0)).rgb - hs;
			vec3 hz = texture(height_a, uv + vec2(0.0, e)).rgb - hs;
			vec3 pick = vec3((1.0 - path) * (1.0 - beach) * .8, max(path, field) * .7, beach * 1.1) * (1.0 - sett);
			grad = vec3(-dot(hx, pick), 0.0, -dot(hz, pick)) * 1.1 * near;
			if (sett > 0.0) grad += vec3(sh - texture(height_b, su + vec2(.003, 0.0)).r, 0.0, sh - texture(height_b, su + vec2(0.0, .003)).r) * 1.5 * sett * near;
		}
		// Elevation also raises kind.b. Avoid painting a distant canopy
		// across open summit grass, rock shelves and dry hills.
		away *= 1.-max(climate.z,climate.x);
		float forest = smoothstep(235.,395.,dist)*climate.y*(1.-path)*(1.-field)*(1.-beach)*(1.-sett);
		away = max(away,forest*(.55+.34*macro));
		if (away > 0.0) base = mix(base, canopy(wp, n, dist), away);
		// Sun-bleached oats, blue-green summit vegetation and dark moist understory.
		float grassland = (1.-beach)*(1.-sett)*(1.-path)*(1.-field);
		float patchiness = smoothstep(.28,.72,macro*.63+mid*.37);
		base *= mix(vec3(1.),vec3(1.34,1.11,.78),lowland.z*grassland);
		base *= mix(vec3(1.),mix(vec3(.81,1.01,.81),vec3(1.37,1.18,.79),patchiness),lowland.y*grassland);
		float parched = climate.x * grassland * (.52+.48*patchiness);
		base = mix(base,base*vec3(2.25,1.07,.65)+vec3(.080,.033,.004),parched);
		base *= mix(vec3(1.),vec3(.70,.95,.94),climate.y*grassland);
		base *= mix(vec3(1.),vec3(.84,.95,1.20),climate.z*grassland);
		// Side projections keep the rock's bedding readable at steep mine portals.
		// Grass breaks up over dry, sun-facing shoulders below the high range.
		float shoulder = smoothstep(.04,.25,1.-n.y)*smoothstep(3.,9.,wp.y)*grassland;
		float bank = (1.-smoothstep(.53,.88,n.y+(mid-.5)*.22))*grassland;
		float worn = bank*smoothstep(.30,.72,mid*.74+macro*.26);
		base = mix(base,texture(earth_tex,uv2*1.35).rgb*vec3(.65,.61,.43),worn*.78);
		float light = clamp(.45+.48*n.x-.35*n.z+.70*(mid-.5),0.,1.);
		base *= mix(vec3(1.),mix(vec3(.64,.84,.82),vec3(1.52,1.25,.76),light),shoulder);
		float exposure = max(max(climate.z,climate.w),smoothstep(30.,42.,wp.y));
		exposure = max(exposure,shoulder*(.36+.64*patchiness));
		float cliff = (1.-smoothstep(.68,.89,n.y+.10*(mid-.5)))*exposure;
		cliff = max(cliff, climate.w*smoothstep(.50,.86,patchiness)*.64)*(1.-path);
		if (cliff > .01) {
			// Blend samples, never UV coordinates. Varying projection angles over
			// world coordinates would stretch a single texel across whole slopes.
			vec3 weights = pow(abs(n),vec3(4.));
			weights /= dot(weights,vec3(1.));
			vec3 q = wp*.165 + vec3(.10*mid,.20*macro+.04*mid,.14*macro);
			vec3 strata = texture(rock_tex,q.zy).rgb*weights.x
				+ texture(rock_tex,q.xy).rgb*weights.z + texture(rock_tex,q.xz).rgb*weights.y;
			// Tilted iron seams fade in patches rather than striping the whole hill.
			float seam = wp.y + dot(wp.xz,vec2(.14,-.065)) + macro*3.2 + mid*.55;
			float iron = broad(vec2(dot(wp.xz,vec2(.019,.023)),seam*.091));
			float band = smoothstep(.40,.71,iron*.63+macro*.24+mid*.13);
			vec3 oxide = mix(vec3(.76,.77,.81),vec3(1.13,.78,.56),band);
			float ledge = broad(vec2(dot(wp.xz,vec2(.022,.035)),seam*.31+mid*.34));
			float lip = smoothstep(.53,.72,ledge)*smoothstep(.31,.60,macro);
			strata *= mix(.74,1.21,smoothstep(.23,.68,ledge));
			strata += vec3(.065,.045,.024)*lip;
			base = mix(base,strata*oxide*(.68+macro*.50),cliff);
		}
	}
	ALBEDO = base * cloud_tint(height_b, wp);
	ROUGHNESS = rough;
	SPECULAR = .25;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + grad), 0.0)).xyz);
}
