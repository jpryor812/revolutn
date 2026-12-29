extends RefCounted
## combat/alien's support cycle on HQ's metre grid. Reserve a reachable
## hiding spot only if a real step to the side opens a line of fire.
const Soldier=preload("res://scripts/combat/alien.gd")
const Cover=preload("res://scripts/hq/estate_cover.gd")
var phase=""
var anchor=Vector3.INF
var peek=Vector3.INF
var mark
var until=0.
var search_at=0.
var peeks=0
var bursts=0
var previous=Vector3.INF
var last_known=Vector3.INF

func release(c):
	phase=""
	previous=anchor
	anchor=Vector3.INF
	search_at=c.elapsed+.55
	mark=null

func find(c,a,target,reach):
	var best=INF
	var p=c.planar(a.position)
	var threat=c.planar(target.position)
	var team=c.foes if a.enemy else c.friends
	for o in c.obstacles:
		var rect=o.shape
		var center=rect.get_center()
		if center.distance_squared_to(p)>12.*12. or c.obstacle_height(o)<1.45:continue
		if o.building and (o.building.hp<=0 or o.building.kind=="gate"):continue
		var away=threat.direction_to(center)
		var normal=Vector2(signf(away.x),0) if absf(away.x)>absf(away.y) else Vector2(0,signf(away.y))
		var across=normal.orthogonal()
		var hide=center+normal*(absf(normal.dot(rect.size))*.5+.66)
		var width=absf(across.dot(rect.size))*.5
		if width>2.5:continue
		var cost=hide.distance_to(p)+width+absf(hide.distance_to(threat)-19.)*.25
		if cost>=best:continue
		var foot=c.ground(hide)
		if absf(foot.y-a.position.y)>1.8 or foot.distance_squared_to(previous)<2.25:continue
		if not Cover.clear_path(c,p,hide) or not c.obstructed(foot,target.position,target.tower):continue
		var reserved=false
		for other in team:
			if other!=a and other.hp>0 and other.tactics.anchor.distance_squared_to(foot)<2.25:
				reserved=true
				break
		if reserved:continue
		for side in [1.,-1.]:
			var edge=hide+side*across*(width+.8)
			var distance=edge.distance_to(threat)
			if distance<7. or distance>reach or not Cover.clear_path(c,hide,edge):continue
			var shot=c.ground(edge)
			if c.obstructed(shot,target.position,target.tower):continue
			anchor=foot
			peek=shot
			best=cost
			break
	if anchor.is_finite():
		mark=target
		last_known=target.position
		phase="move"
		peeks=Soldier.PEEKS_PER_SPOT
		until=c.elapsed+anchor.distance_to(a.position)/3.+.85
		a.route.clear()
		a.blocked=false
	else:
		search_at=c.elapsed+1.
		previous=Vector3.INF

# true means the cover cycle owns movement this tick. When exposed,
# return control to the ordinary rifle so accuracy and cadence stay shared.
func step(c,a,target,reach):
	if a.tower:return false
	if phase=="":
		if not target or c.elapsed<search_at or a.position.distance_to(target.position)>reach:return false
		if target.hero and not a.tracking_founder:return false
		find(c,a,target,reach)
		if phase=="":return false
	if mark.hp<=0 or a.position.distance_to(mark.position)<6. or last_known.distance_to(mark.position)>6.:
		release(c)
		return false
	if phase=="fire":
		if c.elapsed<until and bursts>0 and not c.obstructed(a.position,mark.position,mark.tower):
			return false
		peeks-=1
		if peeks==0:
			release(c)
			return false
		phase="move"
		until=c.elapsed+2.
	if phase=="duck":
		a.velocity=Vector3.ZERO
		if c.elapsed<until:return true
		phase="peek"
		until=c.elapsed+2.
	var point=anchor if phase=="move" else peek
	var gap=a.position.distance_to(point)
	if gap>.17:
		if c.elapsed>until:
			release(c)
			return false
		c.seek(a,point,minf(4.8,gap*5.5))
		return true
	a.velocity=Vector3.ZERO
	a.face(last_known)
	if phase=="move":
		phase="duck"
		until=c.elapsed+c.rng.randf_range(Soldier.DUCK_MIN,Soldier.DUCK_MAX)
	else:
		phase="fire"
		until=c.elapsed+Soldier.PEEK_TIME
		bursts=c.rng.randi_range(Soldier.PEEK_BURSTS_MIN,Soldier.PEEK_BURSTS_MAX)
		a.cooldown=maxf(a.cooldown,Soldier.PEEK_REACTION)
	return true
