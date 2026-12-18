extends RefCounted
## The wagon road through the limestone cut, in world metres. Track paint,
## clearance, the heightfield and the column's steering use the same curve.
const RL := preload("res://scripts/world/ranch_layout.gd")
# The upper cut is close to home. Its floor returns to grade before
# the perimeter so the crossing, creek and outer switchback stay intact.
const CREST := RL.CENTER.y
const TURN := CREST - 16.
const APEX := TURN - 28.
const RETURN := APEX - 30.
const RIM := RL.CENTER.y - RL.HALF.y
const OUTER_TURN := RIM - 23.
const NORTH := -218.

static func x_at(z: float) -> float:
	if z >= RIM:
		return 14.*smoothstep(0.,TURN-APEX,TURN-z)*smoothstep(RETURN,APEX,z)
	return -31.*smoothstep(0.,36.,OUTER_TURN-z)*smoothstep(NORTH,-168.,z)

static func offset(p: Vector2) -> float:
	if p.y>=TURN or p.y<NORTH:
		return p.x
	var slope := x_at(p.y+.5)-x_at(p.y-.5)
	return (p.x-x_at(p.y))/sqrt(1.+slope*slope)

# Soft-sided ridges behind the hard faces. Keep the original bank and
# shallow crossing at the bottom of the grade.
const RIDGES := [
	# centre x/z, transverse/longitudinal radius, rise
	[-5.,-158.,21.,18.,8.3], [12.,-153.,21.,15.,5.8],
	[-24.,-175.,13.,19.,5.1], [-46.,-151.,19.,20.,6.7],
	[-39.,-184.,16.,22.,5.5], [21.,-126.,13.,14.,3.4],
	[-27.,-121.,14.,12.,4.1], [-17.,-122.,6.,12.,1.4],
	[10.,-119.,7.,13.,2.3], [32.,-169.,21.,20.,4.7],
	[0.,-184.,14.,21.,4.6], [-32.,-204.,22.,13.,3.2]
]

# Cut down the track, feather across the shoulders, and bank the blind
# side of the turn. Leave flat ground at the yard end for the first wall.
static func _upper_grade(x: float, z: float) -> float:
	if z >= CREST or z <= RETURN or x < -16. or x > 32.: return 0.
	var road := offset(Vector2(x,z))
	# The cut starts north of the banana field, so the village and field stay level.
	var grade := smoothstep(0.,TURN-APEX,TURN-z)*smoothstep(RETURN,APEX,z)
	var bed := -3.1*grade*(1.-smoothstep(3.2,14.,absf(road)))
	var bank := maxf(0.,1.-pow((x+1.)/14.,2)-pow((z+63.)/20.,2))
	# A rounded spur on the inside shoulder closes the low gap between faces.
	var spur := maxf(0.,1.-pow((x-6.)/8.,2)-pow((z+62.)/11.,2))
	return bed+(3.35*bank*bank+1.85*spur*spur)*smoothstep(3.4,8.,-road)

static func rise(x: float,z: float) -> float:
	if z>RIM: return _upper_grade(x,z)
	if z<NORTH or x < -66. or x>55.: return 0.
	var h := 0.
	for m in RIDGES:
		var u:float=(x-m[0])/m[2]
		var v:float=(z-m[1])/m[3]
		var t := 1.-u*u-v*v
		if t>0.: h+=m[4]*t*t
	if h==0.: return 0.
	var road := absf(offset(Vector2(x,z)))
	# Shallow runoff channels in the high faces, away from the travel lane.
	var channel := sin(.47*x+.17*z+sin(z*.29))+.48*sin(.77*z-.33*x)
	h *= 1.+smoothstep(8.,16.,road)*(.077*channel+.064*sin(x*.34-z*.21))
	# Keep the north toe of the ramp gently graded through the dry crossing.
	var toe := smoothstep(40.,54.,RIM-z) if z < RIM-30. else 1.
	return h*toe*smoothstep(3.4,10.,road)*smoothstep(0.,7.,RIM-z)*smoothstep(3.4,8.,absf(RL.edge_distance(x,z)-RL.MOAT_D))

## The guards' home-made battlements: a flat-topped bank of earth under each post, high
## enough to see over the brow to the causeway, with a ramp up the back for boots.
## Local x/z of the post, rise above the hilltop, flat radius, way the ramp runs down.
const BANKS := [
	[Vector2(-6., -62.), 2.4, 1.75, Vector2(-.55, .83)],
	[Vector2(8.5, -63.6), 2.4, 1.6, Vector2(.86, .5)],
	[Vector2(-1., -47.4), 4.3, 1.9, Vector2(-.5, .86)],
]
## Height of the causeway's deck, `edge` metres out from the hilltop.
static func deck_height(edge: float) -> float:
	return 1.62 - (edge - RL.MOAT_D) * DECK_SLOPE

const DECK_SLOPE := .115

static func earthworks(x: float, z: float, h: float) -> float:
	var p := RL.to_local(x, z)
	if absf(p.x) < 24. and p.y < -34. and p.y > -76.:
		for b in BANKS:
			var d: Vector2 = p - b[0]
			var r := d.length()
			if r > 12.: continue
			var top: float = RL.HILL + b[1]
			var flat: float = b[2]
			var along := d.dot(b[3])
			var off := absf(d.cross(b[3]))
			var bank := top - maxf(r - flat, 0.) * 1.9
			var ramp := top - maxf(along - flat + .4, 0.) * .46 - maxf(off - 1.15, 0.) * 1.9
			if along < 0.: ramp = -99.
			h = maxf(h, maxf(bank, ramp))
	# The stone causeway: one even slope across the creek, high enough for arches under it.
	var edge := RL.edge_distance(x, z)
	if edge > 14. and edge < 46. and p.y < 0. and absf(p.x) < 7.:
		var deck := (1. - smoothstep(9., 13., absf(edge - RL.MOAT_D))) * (1. - smoothstep(RL.BRIDGE_HALF - .1, RL.BRIDGE_HALF + .9, absf(p.x)))
		h = lerpf(h, deck_height(edge), deck)
	return h

## The road comes down off the causeway's north-west corner on a bank of earth, without a step.
static func road_bank(x: float, z: float) -> float:
	var p := RL.to_local(x, z)
	if p.x > -4.6 or p.x < -22. or p.y > -113. or p.y < -134.:
		return -99.
	var deck := minf(deck_height(RL.edge_distance(x, z)), 1.4)
	return deck - maxf(-6.3 - p.x, 0.) * .06 - maxf(absf(offset(Vector2(x, z))) - 2.1, 0.) * 2.

# Centre x/z, horizontal spread, vertical scale, depth. The low stones on
# the east shoulder form steps to the larger overlook above the bend.
const CUT := [
	[-17.5,-125.,3.2,2.9,3.4],[-25.,-137.5,4.3,3.2,3.6],[-26.,-118.,4.2,3.3,3.8],
	[-16.5,-117.,2.4,1.95,2.7],[-14.5,-113.,1.45,1.23,1.3],
	[9.4,-116.,2.1,1.4,1.65],[11.3,-119.,2.45,1.9,1.8],
	[11.5,-126.,4.8,3.15,4.4],[16.,-125.,3.5,2.4,3.4],
	[10.3,-122.5,1.7,1.14,1.4],[11.2,-129.,2.,1.6,1.7],
	[12.5,-131.5,2.7,1.9,1.45],[18.,-118.,3.8,2.5,3.3],
	[-4.,-147.,4.9,4.1,4.6],[1.,-145.,4.4,4.8,4.6],
	[5.3,-142.5,3.4,2.7,3.2],[9.,-145.,4.2,3.5,4.],
	[15.,-143.,4.6,3.6,3.5],[-10.,-152.,5.3,3.5,4.],
	[-18.6,-155.5,3.9,4.8,3.8],[-20.,-162.,4.7,3.9,5.],[-39.,-164.,3.2,2.3,4.],
	[-33.,-147.,4.,3.8,3.],[-24.,-142.,4.,2.65,3.],
	[-17.,-139.8,2.6,2.6,2.1],[-42.,-182.,4.4,3.6,4.]
]
# Staggered mossy rocks in the funnel: cover for both sides, with the cart lane, the guard
# posts and the long view down to the land bridge left open. None in the village or field.
const CLAIM := [
	[-8.6,-96.,1.94,1.32,1.55],[10.8,-89.,2.1,1.5,1.8],
	[-13.2,-74.,2.6,1.7,2.1],[20.7,-64.,3.1,2.05,2.8],
	[-12.4,-55.,2.9,1.9,2.5],[18.6,-55.,3.6,2.6,3.2],
	[18.8,-74.,3.0,2.2,2.9],[-24.,-57.,2.6,1.9,2.2]
]

static func stones(t,batches: Array) -> void:
	var r:=RandomNumberGenerator.new()
	r.seed=188612
	for spec in CUT+CLAIM:
		var c:=Vector2(spec[0],spec[1])
		var radius:float=spec[2]
		var yard:=c.y>RIM
		var bearing:=r.randf()*TAU
		for n in 16:
			var scale:=1. if n==0 else (r.randf_range(.31,.62) if n<4 else r.randf_range(.04,.18))
			var p:=c
			if n>0:
				p+=Vector2.from_angle(bearing+n*2.4)*radius*r.randf_range(.82,1.22 if n<4 else 1.85)
			var w:=radius*scale
			var h:float=spec[3]*scale
			if n>0 and (absf(offset(p))<3.5+w or t.near_water(p.x,p.y,w) or t._in_building_footprint(p,2.)): continue
			var basis:=Basis.from_euler(Vector3(r.randf_range(-.09,.09),bearing+n*.38,r.randf_range(-.16,.16))).scaled(Vector3(w,h,spec[4]*scale))
			var at:=Vector3(p.x,t.ground_height(p.x,p.y)+h*.26,p.y)
			var solid:=n==0 or (n<4 and w>.54)
			t._rock(batches,Transform3D(basis,at),h>2.7,solid)
			if solid: t.obstacles.append([p,w*1.08,not yard and RL.edge_distance(p.x,p.y)>2.])
