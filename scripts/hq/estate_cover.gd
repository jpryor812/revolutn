extends RefCounted
## The estate has a grid of axis-aligned collision bounds. Probe that grid in
## place of physics rays, then use the original CoverSpot and its motion.
const Spot=preload("res://scripts/combat/cover_spot.gd")

static func low(o):
	if o.get("height",0.)>0.:return o.height<1.3
	return o.building.get("kind","")=="barricade" or (not o.building and o.shape.size.y<1.)

static func clear_path(c,a,b):
	var n=maxi(1,ceili(a.distance_to(b)/.22))
	for i in range(1,n+1):
		var pt=a.lerp(b,float(i)/n)
		if not c.can_walk(pt):return false
	return true

static func find(c,rush):
	var front=Vector2(-sin(c.g.yaw),-cos(c.g.yaw))
	var start=c.planar(c.player.position)
	for angle in [0.,.52,-.52,1.05,-1.05,1.57,-1.57]:
		var ray=front.rotated(-angle)
		var reach=3.4 if rush and absf(angle)<.6 else 1.85
		for i in range(1,ceili(reach*10)+1):
			var pt=start+ray*i*.1
			var o=c.solid(pt,true)
			if not o:continue
			var shape=o.shape
			var hit=pt.clamp(shape.position,shape.end)
			if pt.distance_to(hit)>.1:continue
			var normal=pt-hit
			if normal.length_squared()<.00001:normal=-ray
			if absf(normal.x)>absf(normal.y):normal=Vector2(signf(normal.x),0.)
			else:normal=Vector2(0.,signf(normal.y))
			var base=hit+normal*Spot.GAP
			if normal.dot(start-hit)<.25 or not clear_path(c,start,base):break
			var spot=configure(c,c.ground(base),Vector3(normal.x,0.,normal.y))
			if spot:return spot
			break
	return null

static func intact(c,spot):
	var pt=spot.anchor-spot.normal*(Spot.GAP+.1)
	return not c.solid(c.planar(pt),true).is_empty()

static func configure(c,anchor,normal):
	var spot=Spot.new()
	spot.normal=normal
	spot.anchor=c.ground(c.planar(anchor))
	var edge=c.planar(anchor-normal*Spot.GAP)
	var o=c.solid(edge,true)
	if not o or not c.can_walk(c.planar(anchor)) or absf(spot.anchor.y-c.player.position.y)>Spot.MAX_STEP:return null
	var tangent=spot.tangent()
	for side in [-1.,1.]:
		if not c.solid(edge+c.planar(tangent)*.16*side,true):return null
	spot.peek=spot.anchor
	spot.blocked=not low(o)
	if not spot.blocked:return spot
	# For high walls, find the nearest end with standing room and a clear
	# line around it. Both the anchor and the peek are actual walking targets.
	for i in 9:
		for side in [1,-1]:
			var at=c.planar(anchor+tangent*side*(.48+i*.24))
			if c.solid(at-c.planar(normal)*Spot.GAP,true):continue
			if c.solid(at-c.planar(normal*Spot.GAP+tangent*side*.35),true):continue
			var floor_pos=c.ground(at)
			if absf(floor_pos.y-spot.anchor.y)>Spot.MAX_STEP:continue
			if not clear_path(c,c.planar(anchor),at):continue
			spot.peek=floor_pos
			spot.side=side
			spot.blocked=false
			return spot
	return spot
