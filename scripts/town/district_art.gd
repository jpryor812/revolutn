extends RefCounted
## Shared stage pieces. Coordinates are local metres, +Z faces the approach.
const A=preload("res://scripts/town/town_art.gd")
const C=preload("res://scripts/town/coastal_art.gd")
const Batch=preload("res://scripts/town/harbor_life.gd")
const IRON="31404a"
const WOOD="875438"
const GOLD="edac41"
const IVORY="ffe8b7"

static func node(parent,at:=Vector3.ZERO):
	var n=Node3D.new()
	parent.add_child(n)
	n.position=at
	return n

static func hit(parent,at,size):
	var b=StaticBody3D.new()
	parent.add_child(b)
	b.position=at
	var shape=CollisionShape3D.new()
	b.add_child(shape)
	shape.shape=BoxShape3D.new()
	shape.shape.size=size
	return b

static func block(parent,at,size,color,solid=false):
	if solid:hit(parent,at,size)
	return A._box(parent,size,color,at)

static func signpost(parent,words,at,scale=.006,reach=40.,ink=IVORY):
	var l=Label3D.new()
	parent.add_child(l)
	l.position=at
	l.text=words
	l.font_size=48
	l.outline_size=5
	l.pixel_size=scale
	l.modulate=Color(ink)
	l.visibility_range_end=reach
	l.double_sided=true
	return l

static func truss(n,a,b,w=.12,col=WOOD):
	C.beam(n,a,b,w,col)

static func shed(n,w,h,d,paint):
	block(n,Vector3(0,h*.5-.7,0),Vector3(w,h+1.4,d),IVORY,true)
	for side in [-1,1]:
		for z in [-d*.5,d*.5]:
			block(n,Vector3(side*w*.5,h*.5-.4,z),Vector3(.28,h+1.,.28),paint)
		for z in [-d*.24,d*.24]:
			block(n,Vector3(side*w*.505,1.9,z),Vector3(.13,1.52,1.25),paint)
			block(n,Vector3(side*(w*.5+.09),1.9,z),Vector3(.09,1.25,.9),IRON)
		block(n,Vector3(side*w*.25,h+.55,0),Vector3(.58+w*.55,.22,d+.95),paint).rotation.z=-side*.29
		block(n,Vector3(side*w*.32,1.85,d*.5+.02),Vector3(1.3,1.45,.17),paint)
		block(n,Vector3(side*w*.32,1.85,d*.5+.12),Vector3(.92,1.17,.1),"244a50")
		for y in 4:
			block(n,Vector3(side*w*.32,1.45+y*.28,d*.5+.18),Vector3(1,.047,.07),IVORY)
	block(n,Vector3(0,h+.39,0),Vector3(w*.73,.8,d),paint)
	block(n,Vector3(0,h+.9,0),Vector3(w*.37,.62,d),paint)
	block(n,Vector3(0,1.29,d*.5),Vector3(1.6,2.6,.18),WOOD)
	for x in [-.88,0,.88]:block(n,Vector3(x,1.3,d*.5+.09),Vector3(.093,2.65,.11),paint)
	for i in 13:
		block(n,Vector3((i-6)*w/13.,2.98,d*.5+.61),Vector3(w/13.+.01,.1,1.55),IVORY if i%2 else paint).rotation.x=.23
	block(n,Vector3(0,.29,0),Vector3(w+.16,.55,d+.18),paint)

static func lamp(n,p,lit=true):
	A._tube(n,.13,.13,.4,"ffc35b",p)
	for y in [-.23,.23]:
		A._tube(n,.18,.18,.08,IRON,p+Vector3.UP*y)
	if lit:
		var light=OmniLight3D.new()
		n.add_child(light)
		light.position=p
		light.light_color=Color("ffcd88")
		light.light_energy=2.
		light.omni_range=8.
		light.distance_fade_enabled=true
		light.distance_fade_begin=28
		light.distance_fade_length=10

static func bake(n,range_m=110.):
	Batch.batch(n,null,range_m)
