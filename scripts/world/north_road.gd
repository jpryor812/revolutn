extends RefCounted
## World coordinates. The last bend opens onto a second plateau at the grid's base height.
const CENTER := Vector2(-96,-476)
const LOT := Rect2(-128,-508,64,64)
const CUT := -346.0
const MILL := Vector2(-18,-14)
const DEPOT := Vector2(-8,11)
const LEADER := Vector2(-3,2)
const FIELD := Vector2(15,-13)
const HOMES := [Vector2(-16,1),Vector2(-21,11),Vector2(-20,21),Vector2(10,22),Vector2(21,19),Vector2(23,8)]
const LOGS := [Vector2(-27,-18),Vector2(-22,-25),Vector2(-30,-8)]
const Pass = preload("res://scripts/world/ranch_pass.gd")

static func lane(z: float) -> float:
	if z > -218.: return Pass.x_at(z)
	return 37.*smoothstep(-218.,-279.,z)-89.*smoothstep(-279.,-335.,z)-44.*smoothstep(-359.,-436.,z)

static func trail(z: float) -> Vector2:
	return Vector2(lane(z),z)

static func height(x: float,z: float,h: float) -> float:
	if z > -215.: return h
	var dx := absf(x-lane(z))
	var town := maxf(absf(x-CENTER.x),absf(z-CENTER.y))
	var road := 6.*smoothstep(-218.,-320.,z)+9.*smoothstep(-228.,-272.,z)*smoothstep(-328.,-275.,z)
	road -= 1.35*(1.-smoothstep(2.,7.,absf(z-CUT)))
	var weight := (1.-smoothstep(7.,35.,dx))*smoothstep(-215.,-226.,z)*smoothstep(-570.,-534.,z)
	# Grade the new tracks so the wagon never has to climb the raw ridge face.
	var p:=Vector2(x,z)
	var track_height:=lerpf(road,14.+3.*sin(x*.024)+2.*cos(z*.031),smoothstep(8.,100.,dx))
	var graded:=lerpf(h,track_height,(1.-smoothstep(6.,46.,local_paths(p)))*smoothstep(-216.,-255.,z)*smoothstep(-745.,-720.,z))
	return lerpf(lerpf(graded,road,weight),6.,1.-smoothstep(37.,62.,town))

# East/west paths leave the north road at three junctions. Cart traffic,
# ground paint, map lines and clearances share these curves.
const FORKS := [-300.,-385.,-516.]
static func branch(x:float, z:float) -> Vector2:
	return Vector2(x,z+9.*sin(x*.036)+4.*sin(x*.073))

static func flank(z:float, side:float) -> Vector2:
	return Vector2(side*(216.+14.*sin(z*.046)),z)

const OUTER_FORK := -705.
const CROSSINGS := [-300.,-385.,-516.,OUTER_FORK]
static func outer_flank(z:float, side:float) -> Vector2:
	return flank(z,side)+Vector2(side*244.,0)

# Signed offsets also drive shader ruts. Keep the river approaches level.
const BRIDGES=[-300.,-516.,-875.,-1260.,-1530.]
static func trunk(z:float,side:float)->float:
	var bend=sin(z*.013)*21.+sin(.028*z)*8.
	return side*(lerpf(1019.,lerpf(1031.,1020.+bend,smoothstep(25.,205.,-z)),smoothstep(-1580.,-1470.,z)))

static func arterial(p:Vector2)->Vector2:
	var ax=absf(p.x)
	var along=99.
	var across=99.
	if p.y> -1625. and p.y<30. and ax>850.:
		along=ax-trunk(p.y,1.)
	if p.y< -680. and p.y> -1550. and ax<600.:
		# Swing clear of both council ridges before traversing the saddle.
		var ridge=42.*smoothstep(124.,35.,absf(p.y+1169.)) if p.x>0 else 21.*smoothstep(130.,56.,absf(p.y+1386.))
		along=ax-(450.+32.*sin(.014*p.y)+14.*cos(.029*p.y)+ridge)
		var middle=p.x+96.-(sin((p.y+520.)*.014)*41.+sin((p.y+520.)*.033)*10.)
		if absf(middle)<absf(along):along=middle
	if p.y< -510. and p.y>= -680. and ax<225.:along=p.x+96.-(sin((p.y+520.)*.014)*41.+sin((p.y+520.)*.033)*10.)
	if ax<1060. and p.y< -250.:
		var z=-300. if p.y> -405. else (-516. if p.y> -680. else (-875. if p.y> -1060. else (-1260. if p.y> -1400. else -1530.)))
		if z< -680. or ax>440.:
			var curve=(16.*sin(.016*p.x+z)+6.*sin(.033*p.x))*smoothstep(0.,80.,absf(p.x+618.)-137.)
			if z> -680.:
				curve=lerpf(branch(p.x,0.).y,curve,smoothstep(465.,510.,ax))
			across=p.y-z-curve
	return Vector2(along,across)

static func paths(p:Vector2) -> float:
	var lanes=arterial(p).abs()
	return minf(minf(lanes.x,lanes.y),local_paths(p))

static func local_paths(p:Vector2) -> float:
	if p.y> -174. or p.y< -733.: return 999.
	var x:=absf(p.x)
	var d:=absf(x-flank(p.y,1.).x)
	if p.y< -274.: d=minf(d,absf(x-outer_flank(p.y,1.).x))
	if x<475.:
		var bend:=branch(p.x,0.).y
		for z in CROSSINGS: d=minf(d,absf(p.y-z-bend))
	return d

# Keep big rocks and canopies off flags, doors and specialist booths.
const SQUARES=[Vector2(-211,-298),Vector2(213,-385),Vector2(-92,-531),
	Vector2(97,-509),Vector2(196,-296),Vector2(-213,-388),
	Vector2(-103,-296),Vector2(208,-503),Vector2(70,-377),Vector2(-235,-455)]
static func reserved(p:Vector2) -> bool:
	for square in SQUARES:
		if p.distance_squared_to(square)<17.*17.: return true
	return false

static func pace(p:Vector2) -> float:
	if p.y > -219. or LOT.grow(8).has_point(p): return 1.
	if p.y> -532. and absf(p.x-lane(p.y))<3.: return 1.15
	var distance:=paths(p)
	if distance<3.: return 1.
	var grove:=sin(p.x*.086)+cos(p.y*.093)
	return lerpf(1.,.68 if grove>1. else .87,smoothstep(4.,12.,distance))

static func track(at: Vector2) -> float:
	var q := at-CENTER
	var main := maxf(absf(at.x-lane(at.y)), -at.y-532.)
	var east := maxf(absf(q.y),absf(q.x)-24.)
	var mill := maxf(absf(q.x+12.),absf(q.y)-17.)
	var square := q.length()-3.
	return minf(minf(main,east),minf(mill,square))

static func north(at: Vector3) -> bool:
	return LOT.has_point(Vector2(at.x,at.z))

static func plot(i: int) -> Vector2:
	return FIELD+Vector2((i%4-1.5)*4.,(i/4-1)*5.)

