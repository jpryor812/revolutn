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
	return lerpf(lerpf(h,road,weight),6.,1.-smoothstep(37.,62.,town))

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

