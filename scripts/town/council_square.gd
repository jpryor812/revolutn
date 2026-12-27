extends RefCounted
## A common gathering place with buildings facing the flag. Orient the village
## frontage separately from the terrain search performed for each foundation.
const D=preload("res://scripts/town/district_art.gd")
const PLANS=[
	[Vector2(7,-8),Vector2(8,2),Vector2(-2,9),Vector2(-9,6)],
	[Vector2(8,-6),Vector2(8,6),Vector2(-7,-6),Vector2(-7,6)],
	[Vector2(10,1),Vector2(5,-8),Vector2(-3,-9),Vector2(-10,-4)],
	[Vector2(7,-9),Vector2(9,3),Vector2(-6,9),Vector2(-10,-3)]]
const DYES=["c75436","257f7b","e2aa37","426386","a65066","408451","c07833"]

static func plot(k,side,slot):
	var p=PLANS[k%4][slot]*Vector2(side,1.)
	return p.rotated((k%5-2)*.12)

static func dress(n,at,lots,scene,k):
	if k==5 or k==7:return
	var paint=DYES[k%DYES.size()]
	var posts=D.node(n)
	# A porch-to-porch clothesline, held inside the nearest pair of cottages.
	var first=Vector2.INF
	var second=Vector2.INF
	var gap=17.
	for a in lots:
		for b in lots:
			var d=a.distance_to(b)
			if d<7.8 or d>=gap or Geometry2D.get_closest_point_to_segment(at,a,b).distance_to(at)<5.:continue
			first=a
			second=b
			gap=d
	if not first.is_finite():
		posts.queue_free()
		return
	var line=first.direction_to(second)
	var a=scene.point(first+line*3.3)-n.position
	var b=scene.point(second-line*3.3)-n.position
	var length=a.distance_to(b)
	if length<1.4 or absf(a.y-b.y)>1.1:
		posts.queue_free()
		return
	for foot in [a,b]:
		D.block(posts,foot+Vector3.UP*1.49,Vector3(.11,3.6,.11),D.WOOD)
		D.block(posts,foot+Vector3.UP*3.25,Vector3(.16,.14,.16),D.GOLD)
	var count=clampi(floori(length/.65),3,14)
	var last=a+Vector3.UP*3.16
	for j in count:
		var t=float(j+1)/count
		var end=a.lerp(b,t)+Vector3.UP*(3.16-.34*sin(PI*t))
		D.truss(posts,last,end,.035,"574735")
		var banner=(last+end)*.5
		var color=[paint,D.IVORY,D.GOLD][(j+k)%3]
		var height=.37+.15*cos(j*4.+k)
		D.block(posts,banner-Vector3.UP*height*.5,Vector3(.42,height,.04),color).rotation=Vector3(.1*sin(j),-line.angle(),.08*cos(j))
		last=end
	D.bake(posts,90.)
