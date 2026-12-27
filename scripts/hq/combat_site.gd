extends Node3D
## Short, self-contained set pieces. Their geometry lives only for the visit.
const Art=preload("res://scripts/town/town_art.gd")
const Actor=preload("res://scripts/hq/combat_actor.gd")
var chair
var shapes=[]
var kind=""

func box(at,size,color):
	return Art._box(self,size,color,at)

func sign_at(at,text):
	var l=Label3D.new()
	l.position=at
	l.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	l.text=text
	l.modulate=Color("ffed98")
	l.font_size=42
	l.outline_size=9
	l.pixel_size=.011
	add_child(l)

func hut(p,i):
	var house=load("res://assets/models/village/hut_"+"ab"[i%2]+".glb").instantiate()
	add_child(house)
	house.position=p
	for n in house.find_children("*","MeshInstance3D",true,false):
		n.set_instance_shader_parameter("tint",Color(["f8c764","fa9d77","8cdbba"][i%3]))
	shapes.append(Rect2(Vector2(p.x,p.z)-Vector2(4,3.7),Vector2(8,7.4)))

func make(which):
	kind=which
	var palace=which=="palace"
	box(Vector3(0,-.55,0),Vector3(320,1,320),"81944c")
	box(Vector3(0,-.08,0),Vector3(11,.16,164),"c0a36d")
	box(Vector3(0,-.045,-4),Vector3(114,.08,7),"c0a36d")
	var rng=RandomNumberGenerator.new()
	rng.seed=3581
	for i in 105:
		var tree=MeshInstance3D.new()
		var path=["palm_0_0","mango_0","ceiba_0","raintree_0","palm_1_0"][i%5]
		tree.mesh=load("res://assets/models/nature/plants/"+path+".res")
		var angle=rng.randf_range(0,TAU)
		var radius=rng.randf_range(64.,99.)
		tree.position=Vector3(sin(angle),0,cos(angle))*radius
		tree.rotation.y=rng.randf()*TAU
		tree.scale*=rng.randf_range(.7,1.6)
		add_child(tree)
	if palace:
		box(Vector3(0,6,-56),Vector3(52,12,16),"eac38a")
		for side in [-1,1]:
			var x=side*23.
			box(Vector3(x,9,-54),Vector3(10,18,18),"ca804c")
			box(Vector3(x,18.2,-54),Vector3(11,.6,19),"822c25")
			for y in [3,8,13]:
				for j in [-2,2]:box(Vector3(x+j,y,-44.9),Vector3(2,3,.2),"123d41")
		box(Vector3(0,12,-55),Vector3(40,1,23),"95332a")
		box(Vector3(0,3,-47),Vector3(6,6,2),"512c1a")
		for i in 4:box(Vector3(0,i*.25,-42-i),Vector3(32,.45,2),"ebc289")
		for x in [-16,-12,-8,-4,4,8,12,16]:
			Art._tube(self,.8,.7,11,"fff1c9",Vector3(x,5.5,-45))
		shapes.append(Rect2(-28,-66,56,22))
		sign_at(Vector3(0,9,-43),"PALACIO NACIONAL")
	elif which=="cart":
		var cart=Art.cart()
		add_child(cart)
		cart.position=Vector3(0,0,-23)
		for i in 6:
			var crate=load("res://assets/models/village/banana_crate.glb").instantiate()
			add_child(crate)
			crate.position=Vector3(i%3-1.,.75,-23+i/3)
		sign_at(Vector3(0,3,-23),"GOVERNMENT FREIGHT")
	else:
		for i in 8: hut(Vector3(17 if i%2 else -17,0,-26+14*(i/2)),i)
		chair=Actor.new()
		add_child(chair)
		chair.position=Vector3(0,0,-8)
		chair.outfit("villager",1,{"name":"Council chair"})
		chair.rotation.y=PI
		sign_at(Vector3(0,3.2,-8),"E   •   Meet the council")
	for side in [-1,1]:
		for i in 3:
			var pos=Vector3(side*(7+i*6),0,-13.+i*8)
			for j in 3:box(pos+Vector3(0,.17+j*.33,0),Vector3(4.,.31,.65),"9e743f" if j%2 else "b2935c")
			shapes.append(Rect2(pos.x-2,pos.z-.32,4,.64))
