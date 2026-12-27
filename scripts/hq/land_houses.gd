extends RefCounted
## Reuse the painted coastal kits, service models and Frontier props, fitting
## each master to its physical footprint. Clones share their source meshes.
const A=preload("res://scripts/town/town_art.gd")
const Pieces=preload("res://scripts/build/piece_catalog.gd")
const Services=preload("res://scripts/build/service_art.gd")
const C=preload("res://scripts/hq/catalog.gd")
const SERVICE={"field":"pitch","park":"park","rum":"rum","stand":"stand","restaurant":"bakery","ranch":"dairy","coop":"coop","radio":"radio_post","auto":"auto_peel","gatling":"hand_peel","mortar":"mortar","warehouse":"warehouse","cold":"icehouse","depot":"depot","fertilizer":"compost","packing":"extension","purifier":"purifier","lab":"research_bench","garage":"rack","mill":"generator","irrigation":"well_house","armory":"arms","foundry":"industrial"}
const DEFENSE={"wall":"wood_wall","steel_wall":"scrap_wall","stone_wall":"stone_wall","barricade":"barricade","tower":"guard_tower","pump":"water_pump"}
var kit={}
var plants={}

func load_kit():
	if kit:return
	for name in ["plaza_kit","landmark_kit","office_kit","things_kit","animal_kit","works_kit","hut_a","hut_b"]:
		var scene=load(A.VILLAGE+name+".glb").instantiate()
		for node in scene.find_children("*","MeshInstance3D",true,false):
			kit[name if name.begins_with("hut") else String(node.name)]=node.mesh
		scene.free()

func prop(host,name,at:=Vector3.ZERO,sz:=1.,yaw:=0.):
	var obj=MeshInstance3D.new()
	obj.mesh=kit[name]
	obj.position=at
	obj.rotation.y=yaw
	obj.scale=Vector3.ONE*sz
	host.add_child(obj)
	return obj

func plant(host,stage,at,sz,yaw):
	if not plants.has(stage):plants[stage]=A.plant_parts(stage)
	var root=Node3D.new()
	root.name="Plant"
	root.position=at
	root.scale=Vector3.ONE*sz
	root.rotation.y=yaw
	host.add_child(root,true)
	for part in plants[stage]:
		var mesh=MeshInstance3D.new()
		mesh.mesh=part[0]
		mesh.transform=part[1]
		mesh.material_override=part[2]
		root.add_child(mesh)

func standard(host,kind,d):
	var model=Node3D.new()
	host.add_child(model)
	if kind in SERVICE:
		Services.make(model,SERVICE[kind],null)
	elif kind in DEFENSE:
		Pieces.build_meshes(model,Pieces.get_def(DEFENSE[kind]))
	else:
		prop(model,{"gate":"gate","well":"well","church":"chapel","stable":"donkey_shade","scout":"lookout","statue":"fountain","lumber":"tool_shed"}[kind])
	var bounds=AABB()
	var first=true
	for child in model.get_children():
		if child is MeshInstance3D:
			var a=child.transform*child.mesh.get_aabb()
			bounds=a if first else bounds.merge(a)
			first=false
	var scale_x=d.x/maxf(.1,bounds.size.x)
	var scale_z=d.y/maxf(.1,bounds.size.z)
	var size=minf(scale_x,scale_z)
	if kind in C.LINES:
		model.scale=Vector3(scale_x,1.,minf(1.,scale_z))
	else:
		model.scale=Vector3(size,minf(size,3.4),size)*.93
	model.position=-Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)*model.scale

func road(root,b,d,land):
	var kind=b.kind
	var road_mesh=ArrayMesh.new()
	var vs=PackedVector3Array()
	var ns=PackedVector3Array()
	var uv=PackedVector2Array()
	var c=Vector2(b.x,b.z)
	# Road cells are four metres across. Match all four terrain triangles
	# pairs, even when the middle of the slab is a crest or a hollow.
	var indices=PackedInt32Array()
	for j in 3:
		for i in 3:
			var pt=Vector2(i-1,j-1)*2.
			var h=land.height_at(c+pt)+.07 if kind!="bridge" else .82
			vs.append(Vector3(pt.x,h-root.position.y,pt.y))
			ns.append(Vector3.UP)
			uv.append((c+pt)*.35)
			if i<2 and j<2:
				var k=i+3*j
				indices.append_array(PackedInt32Array([k,k+1,k+3,k+1,k+4,k+3]))
	var arr=[]
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX]=vs
	arr[Mesh.ARRAY_NORMAL]=ns
	arr[Mesh.ARRAY_TEX_UV]=uv
	arr[Mesh.ARRAY_INDEX]=indices
	road_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
	var mat=StandardMaterial3D.new()
	var file={"dirt":"earth","gravel":"rock","paved":"sett","rail":"rock","bridge":"earth"}[kind]
	mat.albedo_texture=load("res://assets/textures/terrain/village_"+file+".jpg")
	mat.albedo_color=Color("b88c65") if kind=="bridge" else Color.WHITE
	var obj=MeshInstance3D.new()
	obj.mesh=road_mesh
	obj.material_override=mat
	root.add_child(obj)
	if kind in ["rail","bridge"]:
		var xf=Node3D.new()
		root.add_child(xf)
		xf.rotation.y=b.get("turn",0)*PI*.5
		xf.position.y=.82-root.position.y if kind=="bridge" else .08
		var forward=Vector2(xf.basis.z.x,xf.basis.z.z)
		var right=Vector2(xf.basis.x.x,xf.basis.x.z)
		for i in 6:
			var z=(i-2.5)*.667
			var at=c+forward*z
			var h=land.height_at(at)-root.position.y if kind=="rail" else 0.
			var tilt=atan((land.height_at(at+right)-land.height_at(at-right))*.5) if kind=="rail" else 0.
			A._box(xf,Vector3(3 if kind=="rail" else 4,.11,.26 if kind=="rail" else .65),"91623b",Vector3(0,.05+h,z),Vector3(0,0,tilt))
		for side in [-1,1]:
			if kind=="bridge":
				A._box(xf,Vector3(.14,.15,4),"384246",Vector3(side*1.94,.15,0))
				continue
			var x=side*.82
			var middle=c+right*x
			for end in [-1,1]:
				var h0=land.height_at(middle)
				var h1=land.height_at(middle+forward*end*2.)
				var dy=(h1-h0)*end
				var y=(h0+h1)*.5-root.position.y+.15
				A._box(xf,Vector3(.14,.15,sqrt(4.+dy*dy)),"384246",Vector3(x,y,end),Vector3(-atan(dy*.5),0,0))

func ruin(host,d):
	for i in 7:
		A._box(host,Vector3(d.x*.46,.21,d.y*.18),"654e41" if i%2 else "473833",Vector3(sin(i*1.6)*d.x*.21,.12+i*.043,cos(i)*d.y*.28),Vector3(.1*i,.6*i,.14))
	sign_at(host,"REPAIR",2.4)

func sign_at(host,text,high):
	var tag=Label3D.new()
	tag.text=text
	tag.modulate=Color("ffdb6e")
	tag.outline_modulate=Color("212817")
	tag.outline_size=9
	tag.font_size=38
	tag.pixel_size=.012
	tag.position.y=high
	tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	tag.visibility_range_end=185
	host.add_child(tag)

func scaffold(host,b,d):
	var h=3.9 if d.x>5 else 1.8
	for side in [-1,1]:
		for other in [-1,1]:
			A._box(host,Vector3(.14,h,.14),"945432",Vector3(side*d.x*.45,h*.5,other*d.y*.45))
		for step in 3:
			var y=h*(step+1)*.32
			A._box(host,Vector3(d.x*.97,.12,.16),"c98a4f",Vector3(0,y,side*d.y*.45))
			A._box(host,Vector3(.18,.14,d.y*.94),"e2aa69",Vector3(side*d.x*.45,y,0))
	A._box(host,Vector3(d.x*.9,.26+b.progress*h*.74,d.y*.89),"b89776",Vector3(0,.13+b.progress*h*.37,0))
	sign_at(host,"%d%%"%floori(100*b.progress),h+.7)

func make(b,land):
	load_kit()
	var p=Node3D.new()
	var id=b.kind
	var d=C.ITEMS[id].size
	p.position=land.ground(Vector2(b.x,b.z))
	if id in C.ROADS and b.progress>=1 and b.hp>0:
		road(p,b,d,land)
		return p
	p.rotation.y=b.get("turn",0)*PI*.5
	if b.hp<=0:
		ruin(p,d)
		return p
	if b.progress<1:
		scaffold(p,b,d)
		return p
	if id not in C.LINES:
		# A slightly deeper footing prevents a gap on the downhill side.
		A._box(p,Vector3(d.x-.2,.7,d.y-.2),"bba680" if id!="farm" else "89613c",Vector3(0,-.29,0))
	if id in SERVICE or id in DEFENSE or id in ["church","lumber","stable","scout","statue","well","gate"]:
		standard(p,id,d)
		if id=="stable":prop(p,"donkey",Vector3(0,.15,d.y*.3),1.1)
		if id=="lumber":prop(p,"firewood",Vector3(-d.x*.31,.1,d.y*.35),1.3)
		if id=="coop":prop(p,"hen",Vector3(d.x*.32,.1,d.y*.35))
		return p
	match id:
		"farm","nursery":
			var factor=d.x/16.
			for j in 2:
				A._box(p,Vector3(d.x-.8,.16,2.1*factor),"61351e",Vector3(0,.1,(j-.5)*6*factor))
				for i in 5:
					plant(p,3 if id=="farm" else 1,Vector3((i-2)*3.*factor,.16,(j-.5)*6*factor),factor,1.35*i+2.25*j)
			prop(p,"scarecrow",Vector3(-d.x*.39,.07,d.y*.42),factor)
			if id=="farm" and b.get("strain","Gros Michel")!="Gros Michel":
				sign_at(p,b.strain,4.5)
		"dock","shipyard":
			var pier=A.pier(28.)
			for part in pier.get_children():
				if part is StaticBody3D:part.free()
			p.add_child(pier)
			pier.scale.x=1.5
			pier.position.y=.95-p.position.y
			prop(p,"mast",Vector3(2.6,pier.position.y,19))
			prop(p,"rope_coil",Vector3(-2,pier.position.y,14))
			prop(p,"crate_stack_a",Vector3(-1.2,pier.position.y,23))
			prop(p,"sign_dock",Vector3(2.8,.1,0))
		"market":
			prop(p,"stall_a",Vector3(2,0,2))
			prop(p,"stall_b",Vector3(-2,0,2))
			prop(p,"cart",Vector3(0,0,-2))
		"quarry","mine":
			prop(p,"tool_shed",Vector3(-2,.1,0),1.4)
			for i in 4: A._tube(p,1.8,.91,1.7+.6*i,"736e65",Vector3(2,0,i*1.85-3))
			prop(p,"cart",Vector3(1,.1,2))
		"peel","mine_trap":
			A._tube(p,.62,.56,.22,"da9c28" if id=="peel" else "473c38",Vector3(0,.15,0))
		"trench":
			A._box(p,Vector3(2,.43,.86),"553620",Vector3(0,.11,0))
		"pool":
			A._box(p,Vector3(d.x-.8,.12,d.y-.8),"3db5cf",Vector3(0,.11,0))
		"light":
			A._tube(p,.18,.11,5,"524e46",Vector3(0,2.5,0))
			A._tube(p,.5,.78,.87,"ffe68d",Vector3(0,5,0),Vector3(PI*.5,0,0))
		_:
			var n=int(b.id)
			var tint=Color(["f2a07f","a5dcbc","9fd0e6","f5b5c4","f8d77f"][n%5])
			if id=="office":tint=Color("ffd978")
			var size=minf(d.x/6.7,d.y/7.1)
			if id=="apartment":size*=1.14
			prop(p,"hut_b" if id=="cottage" and n%2 else "hut_a",Vector3.ZERO,size).set_instance_shader_parameter("tint",tint)
			prop(p,"flowerbed",Vector3(-d.x*.3,.08,d.y*.42))
			if id=="office":
				prop(p,"sign_oficina",Vector3(0,3.6,4.3),1.4)
				prop(p,"flagpole",Vector3(4.8,0,3))
				prop(p,"company_flag",Vector3(4.8,0,3))
			elif id!="cottage":sign_at(p,C.ITEMS[id].title,4.6*size)
	return p
