extends RefCounted
## The player keeps the original southern cove. Both northern settlements
## face out to sea, with the road and inland gate turned toward the island.
const VL=preload("res://scripts/world/village_layout.gd")
const ORIGINS=[VL.RL.CENTER,Vector2(1030,90),Vector2(-1020,-1716),Vector2(1020,-1716)]
const SIGNS=[1.,1.,-1.,-1.]

static func site(x:float,z:float)->int:
	if absf(x-1030.)<98. and z> -54:return 1
	if z< -1572 and absf(absf(x)-1020.)<98.:return 2 if x<0 else 3
	return 0

static func world(i:int,local:Vector2)->Vector2:
	return ORIGINS[i]+local*SIGNS[i]

static func home_point(i:int,x:float,z:float)->Vector2:
	return VL.RL.CENTER+(Vector2(x,z)-ORIGINS[i])*SIGNS[i]

static func weight(q:Vector2)->float:
	return (1.-smoothstep(66.,98.,absf(q.x)))*smoothstep(-164.,-117.,q.y)

static func reserved(p:Vector2,pad:=0.)->bool:
	var i:=site(p.x,p.y)
	if not i:return false
	var q:Vector2=(p-ORIGINS[i])*SIGNS[i]
	return absf(q.x)<(45. if q.y<80 else 68.)+pad and q.y> -108.-pad

static func pose(i:int)->Transform3D:
	var a:float=SIGNS[i]
	var delta:Vector2=ORIGINS[i]-VL.RL.CENTER*a
	return Transform3D(Basis.from_scale(Vector3(a,1,a)),Vector3(delta.x,0,delta.y))
