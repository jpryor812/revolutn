extends Node3D
## Flat expedition sites use the original trail curves and council layouts.
const Art=preload("res://scripts/town/town_art.gd")
const Actor=preload("res://scripts/hq/combat_actor.gd")
const Decor=preload("res://scripts/hq/encounter_decor.gd")
const Road=preload("res://scripts/world/north_road.gd")
const Square=preload("res://scripts/town/council_square.gd")
const FLAG=Vector2(0,-8)
const WAGON=Vector2(0,-23)
var chair
var council_sign
var shapes=[]
var heights={}
var kind=""
var limits=Rect2i(-55,-52,111,105)
var approach=Vector2.UP
var wagon_sign
var alerted=false
var last_seen=Vector3.ZERO

func sign_at(at,text):
	var l=Label3D.new()
	l.position=at
	if kind!="palace":l.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	l.text=text
	l.modulate=Color("ffed98")
	l.font_size=42
	l.outline_size=9
	l.pixel_size=.032 if kind=="palace" else .011
	add_child(l)
	return l

func point(p):
	return Vector3(p.x,0,p.y)

func on_trail(z):
	# Rotate the east-west trail to face the founder's initial camera.
	return Vector2(Road.branch(z-WAGON.y,0.).y,z)

func obstacle(rect,height):
	shapes.append(rect)
	heights[rect]=height

# Same outward search as competition.house_site, with extra clearance
# between pitched roofs for the garden and trading props on each porch.
func house_site(wanted,lots):
	for radius in [0.,3.,6.,9.,12.]:
		for step in (1 if radius==0. else 12):
			var p=wanted+Vector2.from_angle(TAU*step/12.)*radius
			if absf(p.x)<5.8 or p.distance_to(FLAG)<7.:continue
			if lots.any(func(q):return p.distance_to(q)<8.25):continue
			return p
	return Vector2.INF

func council(decor,index):
	# town/competition.build_world, with the search for level foundations
	# omitted on this site's flat ground. Leave a gap on the road to the flag.
	var k=7 if decor.district=="mine" else 8+maxi(0,index)
	var side=1. if k%2==0 else -1.
	var lots=[]
	for i in 4:
		var offset=Square.plot(k,side,i)
		if k==7:offset=[Vector2(-13,0),Vector2(-13,8),Vector2(-5,11),Vector2(3,12)][i]
		var pos=house_site(FLAG+offset,lots)
		if not pos.is_finite():continue
		offset=pos-FLAG
		lots.append(pos)
		var house=decor.prop("hut_a" if i<2 else "hut_b",point(pos),.88,atan2(-offset.x,-offset.y))
		house.set_instance_shader_parameter("tint",Color(["f7ac66","62c3ab","ffffee","ffa992","9dbada","b7da74","f8c43a"][(k-3)%7]))
		var center=pos+offset.normalized()*.4
		obstacle(Rect2(center-Vector2(2.2,2.),Vector2(4.4,4.)),3.2)
	Square.dress(self,FLAG,lots,self,k)
	Art._tube(self,.07,.05,3.3,"764531",point(FLAG)+Vector3(side,1.65,0))
	Art._box(self,Vector3(1.1,.7,.05),"ffbe27",point(FLAG)+Vector3(1.55*side,2.85,0))
	decor.village(lots)
	chair=Actor.new()
	add_child(chair)
	chair.position=point(FLAG)
	var chief=preload("res://scripts/town/recruit_portrait.gd").elder(index)
	chief.name="Village matriarch"
	chair.outfit("matriarch",1,chief)
	chair.rotation.y=PI
	council_sign=sign_at(Vector3(0,3.8,-8),"E   •   Meet the matriarch")

func await_pact():
	chair.show()
	council_sign.text="E   •   Discuss the partnership"
	council_sign.show()

func convoy():
	# Horse, supply boxes and red pennant from town/trail_events.update_convoy.
	var wagon=Art.cart()
	add_child(wagon)
	wagon.position=point(WAGON)
	var tangent=on_trail(WAGON.y+1.)-WAGON
	wagon.rotation.y=atan2(tangent.x,tangent.y)
	var hitch=wagon.find_child("horse",true,false)
	var horse=Art.horse()
	wagon.add_child(horse)
	horse.position=wagon.to_local(hitch.global_position) if hitch else Vector3(0,0,2.45)
	for i in 2:
		Art._box(wagon,Vector3(1.1,.68,.55),"985633",Vector3(0,1.19,i*.62-.42))
	Art._tube(wagon,.06,.06,3.4,"643727",Vector3(.65,1.7,0))
	Art._box(wagon,Vector3(.08,.7,1.1),"b6392c",Vector3(.65,3,-.5))
	obstacle(Rect2(WAGON-Vector2(1,1.1),Vector2(2,2.2)),1.55)
	obstacle(Rect2(Vector2(horse.global_position.x,horse.global_position.z)-Vector2(.52,.8),Vector2(1.04,1.6)),1.7)
	wagon_sign=sign_at(point(WAGON)+Vector3.UP*3.9,"GOVERNMENT FREIGHT")
	wagon_sign.visibility_range_end=30.

func make(which,district="farm",index=0):
	kind=which
	var decor=Decor.new(self,district)
	if which=="village":
		if district=="fish":
			# The northern approach would be in the sea.
			approach=Vector2.DOWN
			limits=Rect2i(-55,-52,111,165)
		else:limits=Rect2i(-55,-126,111,179)
	decor.landscape()
	if which=="palace":
		decor.palace()
		shapes.append(Rect2(-28,-66,56,22))
		sign_at(Vector3(0,10,-43.82),"PALACIO NACIONAL")
		for side in [-1,1]:
			for i in 3:
				var pos=Vector3(side*(7+i*6),0,-13.+i*8)
				decor.cover(pos,i)
				obstacle(Rect2(pos.x-2,pos.z-.32,4,.64),1.05)
	elif which=="cart":
		convoy()
		decor.jungle()
	else:council(decor,index)
	decor.finish()
