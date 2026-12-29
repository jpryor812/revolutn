extends RefCounted
## Metres in estate space. The road swings east around the end of the ridge
## and returns to the straight stretch before it reaches the building plots.
const MOUTH=-24.
const BEND=-31.
const ENTRY=-59.
const CENTRE=14.
const START=-56.
const BOUNDS=Rect2(-46.,-87.,108.,81.)
const HILLS=[
	# x, z, cross-section radii, rise
	[-4.,-28.,18.,17.,13.5],
	[-20.,-48.,21.,19.,8.8],
	[3.,-33.,12.,15.,6.3],
	[-10.,-40.,13.,15.,5.6],
	[33.,-37.,19.,25.,8.8],
	[43.,-24.,17.,15.,4.1],
	[19.,-56.,14.,19.,4.9],
	[22.,-20.,11.,11.,2.7],
	[-14.,-65.,20.,19.,6.2]
]

static func lane(z:float)->float:
	return CENTRE*smoothstep(8.,-BEND,-z)*smoothstep(ENTRY,BEND,z)

static func slope(z:float)->float:
	return lane(z+.5)-lane(z-.5)

static func distance_from_road(p:Vector2)->float:
	var gradient=slope(p.y)
	return (p.x-lane(p.y))/sqrt(1.+gradient*gradient)

static func rise(x:float,z:float)->float:
	# Level ground through town, then a gentle descent to the low point
	# in the pass. Blend the raised terrace back into the coastal plain.
	var edge=-12.-18.*smoothstep(8.,24.,absf(x))
	var terrace=2.35*smoothstep(edge-21.,edge,z)*(1.-smoothstep(44.,64.,z))*(1.-smoothstep(74.,105.,absf(x)))
	if not BOUNDS.has_point(Vector2(x,z)):return terrace
	var mass=0.
	for m in HILLS:
		var dx=(x-m[0])/m[2]
		var dz=(z-m[1])/m[3]
		var t=1.-dx*dx-dz*dz
		if t>0.:mass+=m[4]*t*t
	var offset=absf(distance_from_road(Vector2(x,z)))
	var relief=.074*sin(.43*x+.12*z)+.045*cos(.53*z-.24*x)
	# Widen the shoulder so approaching troops see the barricades around
	# the bend, while the crest still hides the column at its spawn.
	return terrace+mass*(1.+relief)*smoothstep(7.,14.,offset)
