extends RefCounted
## Reuse the painted coastal kits, service models and Frontier props, fitting
## each master to its physical footprint. Clones share their source meshes.
const A=preload("res://scripts/town/town_art.gd")
const Pieces=preload("res://scripts/build/piece_catalog.gd")
const Services=preload("res://scripts/build/service_art.gd")
const C=preload("res://scripts/hq/catalog.gd")
const Plans=preload("res://scripts/hq/land_architecture.gd")
const SERVICE={"generator":"generator","field":"pitch","park":"park","rum":"rum","stand":"stand","restaurant":"bakery","ranch":"dairy","coop":"coop","radio":"radio_post","auto":"auto_peel","gatling":"hand_peel","mortar":"mortar","warehouse":"warehouse","cold":"icehouse","depot":"depot","fertilizer":"compost","purifier":"purifier","lab":"research_bench","garage":"rack","mill":"generator","irrigation":"well_house","armory":"arms","foundry":"industrial"}
const DEFENSE={"wall":"wood_wall","steel_wall":"scrap_wall","stone_wall":"stone_wall","barricade":"barricade","tower":"guard_tower","pump":"water_pump"}
var kit={}
var plants={}
var pavers={}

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

func grove(host,b,f):
	var stage=3 if b.kind=="farm" else 1
	if not plants.has(stage):plants[stage]=A.plant_parts(stage)
	for part in plants[stage]:
		var trees=MultiMesh.new()
		trees.transform_format=MultiMesh.TRANSFORM_3D
		trees.mesh=part[0]
		trees.instance_count=10
		for i in 10:
			var angle=1.35*i+int(b.id)*.76
			var size=f*(.99+.07*cos(angle))
			var at=Vector3((i%5-2)*2.91*f,.29,(3.3 if i>=5 else -3.3)*f)
			trees.set_instance_transform(i,Transform3D(Basis(Vector3.UP,angle).scaled(Vector3.ONE*size),at)*part[1])
		var block=MultiMeshInstance3D.new()
		block.multimesh=trees
		block.material_override=part[2]
		host.add_child(block)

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
	# Frontier walls can be stacks of imported scenes. Measure them in
	# model space, including the fitted transform of each nested scene.
	for child in model.find_children("*","MeshInstance3D",true,false):
		var xf=child.transform
		var parent=child.get_parent()
		while parent!=model:
			xf=parent.transform*xf
			parent=parent.get_parent()
		var a=xf*child.mesh.get_aabb()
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
	Plans.rubble(host,d)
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
	var h=Plans.framing(host,d,b.progress)
	if d.x>=6 and d.y>=6:
		prop(host,"coffee_sacks",Vector3(-d.x*.28,.14,d.y*.25))
		prop(host,"crate_stack_b",Vector3(-d.x*.17,.14,0))
	sign_at(host,"%d%%"%floori(100*b.progress),h+.7)
	var timer=host.get_child(-1)
	timer.name="Completion"
	timer.fixed_size=true
	timer.font_size=20
	timer.pixel_size=.00095
	timer.visibility_range_end=280

func make(b,land):
	load_kit()
	var p=Node3D.new()
	var id=b.kind
	var d=C.ITEMS[id].size
	if id=="small_warehouse":id="warehouse"
	p.position=land.ground(Vector2(b.x,b.z))
	if id in ["dock","shipyard"]:p.position.y=maxf(.95,land.height_at(Vector2(b.x,b.z)))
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
		var footing=A._box(p,Vector3(d.x-.2,.7,d.y-.2),"bba680",Vector3(0,-.29,0))
		var surface="sett"
		if id in ["farm","nursery","ranch","coop","lumber","stable","mine","quarry"]:surface="earth"
		if id in ["cottage","park","field"]:surface="grass"
		if not pavers.has(id):
			var paving=StandardMaterial3D.new()
			paving.albedo_texture=load("res://assets/textures/terrain/village_"+surface+".jpg")
			paving.uv1_scale=Vector3(d.x*.24,d.y*.24,1)
			pavers[id]=paving
		footing.material_override=pavers[id]
	if id in Plans.FACADES or id in ["farm","nursery","office","cottage","dock","shipyard","mine","quarry","pool","peel","mine_trap","light","trench"]:
		Plans.install(p,id,d)
	if id in SERVICE or id in DEFENSE or id in ["church","lumber","stable","scout","statue","well","gate"]:
		standard(p,id,d)
		match id:
			"stable":prop(p,"donkey",Vector3(0,.15,d.y*.29),1.1)
			"lumber":prop(p,"firewood",Vector3(-2.21,.1,3.),1.3)
			"coop":prop(p,"hen",Vector3(d.x*.32,.1,d.y*.35))
			"park":
				prop(p,"bandstand",Vector3(0,.22,-1.85))
				for side in [-1,1]:prop(p,"flowerbed",Vector3(3.7*side,.21,-1.5))
		if id in ["warehouse","depot","cold"]:
			# The shelves reflect the stock ledger, including empty new stores.
			var cargo=Node3D.new()
			cargo.name="Inventory"
			p.add_child(cargo)
			for i in 8:
				var unit=minf(1.15,d.x*.18)
				var at=Vector3((i%4-1.5)*unit,.13+floori(i/4.)*unit*.75,d.y*.39)
				var bundle=Node3D.new()
				cargo.add_child(bundle)
				var key="estate_case_"+id
				if not Plans.Batch.cache.has(key):
					var case_model=Node3D.new()
					Plans.cargo(case_model,0.,0.,0.,1.,id=="cold")
					Plans.Batch.store(key,case_model)
				Plans.Batch.install(bundle,key,null)
				bundle.position=at
				bundle.scale=Vector3.ONE*unit*.94
				bundle.hide()
		return p
	match id:
		"packing":
			# Open work tables, not another cargo shed.
			for side in [-1,1]:
				var x=side*2.4
				A._box(p,Vector3(3.5,.14,1.45),"c68849",Vector3(x,.98,0))
				for leg in [-1,1]:
					for end in [-1,1]:
						A._box(p,Vector3(.14,.96,.14),"64452c",Vector3(x+leg*1.5,.52,end*.55))
				for j in 9:
					A._box(p,Vector3(.42,.08,2.45),"ffe4ac" if j%2 else "238275",Vector3(x+(j-4)*.42,2.6,0),Vector3(.12,0,0))
				for leg in [-1,1]:
					A._box(p,Vector3(.10,2.68,.10),"734527",Vector3(x+leg*1.6,1.36,-.85))
		"farm","nursery":
			var factor=d.x/16.
			grove(p,b,factor)
			if id=="farm":
				sign_at(p,"",6.3)
				var timer=p.get_child(-1)
				timer.name="Bloom"
				timer.modulate=Color.WHITE
				timer.fixed_size=true
				timer.font_size=23
				timer.pixel_size=.0009
				timer.visibility_range_end=115
			prop(p,"scarecrow",Vector3(-d.x*.39,.1,d.y*.4),factor)
			prop(p,"sign_field",Vector3(-d.x*.16,.08,d.y*.42),factor)
			if id=="farm" and b.get("strain","Gros Michel")!="Gros Michel":
				sign_at(p,b.strain,4.5)
		"dock","shipyard":
			var pier=Node3D.new()
			p.add_child(pier)
			Plans.pier(pier)
			pier.position.y=.95-p.position.y
			var drop=.15-pier.position.y
			if absf(drop)>.08:
				A._box(p,Vector3(5.6,.12,sqrt(4.+drop*drop)),"9a6038",Vector3(0,.09-drop*.5,7.6),Vector3(atan(drop*.5),0,0))
			prop(pier,"mast",Vector3(2.6,0,19))
			prop(pier,"rope_coil",Vector3(-2,0,14))
			prop(pier,"pelican",Vector3(2.79,.82,27.36))
			prop(p,"sign_dock",Vector3(2.8,.17,-4.9),1.,PI)
			if id=="shipyard":prop(p,"boat_upturned",Vector3(-4.25,.18,-2.3))
		"market":
			prop(p,"stall_a",Vector3(2,.07,1.4),1.31)
			prop(p,"stall_b",Vector3(-2,.07,1.4),1.31)
			prop(p,"cart",Vector3(0,.07,-2))
			prop(p,"coffee_sacks",Vector3(-3,.07,-2))
			prop(p,"crate_stack_a",Vector3(3,.07,-2))
		"quarry","mine":
			prop(p,"tool_shed",Vector3(-2.8,.1,-1),1.4)
			prop(p,"cart",Vector3(-2,.1,2.45))
		"office","cottage":
			var n=int(b.id)
			var tint=Color(["f2a07f","a5dcbc","9fd0e6","f5b5c4","f8d77f"][n%5])
			if id=="office":tint=Color("ffd978")
			var size=minf(d.x/6.7,d.y/7.4)
			prop(p,"hut_b" if id=="cottage" and n%2 else "hut_a",Vector3.ZERO,size).set_instance_shader_parameter("tint",tint)
			prop(p,"flowerbed",Vector3(-d.x*.3,.08,d.y*.36),.87)
			if id=="office":
				var bench=Node3D.new()
				p.add_child(bench)
				bench.position=Vector3(C.BENCH.x,.1,C.BENCH.y)
				Pieces.build_meshes(bench,Pieces.get_def("workbench"))
				prop(p,"sign_oficina",Vector3(0,3.53,4.21),1.4)
				prop(p,"flagpole",Vector3(4.8,0,3))
				prop(p,"company_flag",Vector3(4.8,0,3),1.,PI).set_instance_shader_parameter("flutter",1.)
				prop(p,"bench",Vector3(-4.78,.08,0),1.,-PI*.5)
			else:
				prop(p,"pot",Vector3(2.88,.07,3.34))
		"embassy","barracks":
			prop(p,"flagpole",Vector3(-3.85,0,d.y*.45))
			prop(p,"company_flag",Vector3(-3.85,0,d.y*.45)).set_instance_shader_parameter("flutter",1.)
		"apartment","duplex","clinic","school":
			for side in [-1,1]:prop(p,"pot",Vector3(side*d.x*.41,.08,d.y*.412),1.28)
		"ammo":prop(p,"crate_stack_a",Vector3(1.74,.07,2.44),.83)
	return p
