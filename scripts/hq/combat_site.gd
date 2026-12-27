extends Node3D
## Short, self-contained set pieces. Their geometry lives only for the visit.
const Art=preload("res://scripts/town/town_art.gd")
const Actor=preload("res://scripts/hq/combat_actor.gd")
const Decor=preload("res://scripts/hq/encounter_decor.gd")
var chair
var shapes=[]
var kind=""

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

func hut(p,i):
	var house=load("res://assets/models/village/hut_"+"ab"[i%2]+".glb").instantiate()
	add_child(house)
	house.position=p
	house.rotation.y=-signf(p.x)*PI*.5
	for n in house.find_children("*","MeshInstance3D",true,false):
		n.set_instance_shader_parameter("tint",Color(["f8c764","fa9d77","8cdbba"][i%3]))
	shapes.append(Rect2(Vector2(p.x,p.z)-Vector2(4,3.7),Vector2(8,7.4)))

func make(which,district="farm"):
	kind=which
	var decor=Decor.new(self,district)
	decor.landscape()
	if which=="palace":
		decor.palace()
		shapes.append(Rect2(-28,-66,56,22))
		sign_at(Vector3(0,10,-43.82),"PALACIO NACIONAL")
	elif which=="cart":
		decor.convoy()
		var cart=Art.cart()
		add_child(cart)
		cart.position=Vector3(0,0,-23)
		for i in 6:
			var crate=load("res://assets/models/village/banana_crate.glb").instantiate()
			add_child(crate)
			crate.scale*=.53
			crate.position=Vector3((i%2-.5)*.65,1.04,-23.43+(i/2)*.44)
		sign_at(Vector3(0,3,-23),"GOVERNMENT FREIGHT")
	else:
		for i in 8: hut(Vector3(17 if i%2 else -17,0,-26+14*(i/2)),i)
		decor.village()
		chair=Actor.new()
		add_child(chair)
		chair.position=Vector3(0,0,-8)
		chair.outfit("villager",1,{"name":"Council chair"})
		chair.rotation.y=PI
		sign_at(Vector3(0,3.2,-8),"E   •   Meet the council")
	for side in [-1,1]:
		for i in 3:
			var pos=Vector3(side*(7+i*6),0,-13.+i*8)
			decor.cover(pos,i)
			shapes.append(Rect2(pos.x-2,pos.z-.32,4,.64))
	decor.finish()
