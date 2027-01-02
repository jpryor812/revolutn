extends RefCounted
## Render placement and the completed building from the same village kit.
const Kit=preload("res://scripts/build/piece_catalog.gd")
const Workshop=preload("res://scripts/build/workshop_art.gd")
const Batch=preload("res://scripts/build/component_mesh.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Ship=preload("res://scripts/world/industrial_ships.gd")
const Home=preload("res://scripts/island/home_art.gd")
const KEYS={"tower":"guard_tower","well":"well_house","wall":"wood_wall"}
const DEFAULT_PAINT=Color("ffe05b")
static var flora={}

class BuildingBody extends StaticBody3D:
	var game
	var firm
	var site
	var tag
	var crop:Node3D
	var stage=-1
	var health:float:
		get: return site.hp
	func damage_fraction():
		return 1.-site.hp/site.max_hp
	func take_damage(amount, _point=Vector3.ZERO, _normal=Vector3.UP, info={}):
		if not game.combat: return
		if info.get("source")==game.survivor:
			if firm.id: game.combat.damage_building(firm,site,amount)
		else:
			game.combat.damage_building(firm,site,amount,false)

static func plant(root,stage):
	if not flora.has(stage):
		flora[stage]=Art.mound_parts() if stage<0 else Art.plant_parts(stage)
	for item in flora[stage]:
		var leaf=MeshInstance3D.new()
		leaf.mesh=item[0]
		leaf.transform=item[1]
		leaf.material_override=item[2]
		root.add_child(leaf)

static func update_tree(site,stage):
	if site.stage==stage: return
	if site.crop:
		site.crop.free()
		site.crop=null
	site.stage=stage
	if stage>=0:
		site.crop=Node3D.new()
		site.add_child(site.crop)
		plant(site.crop,stage)

static func loading_bay(key,height):
	# Work in the village kit's unscaled workshop coordinates. The existing
	# shelves are .47 apart, with their top faces at .217, .687 and 1.157.
	var r=Node3D.new()
	Workshop.plank(r,0,height*.5,-.82,1.85,height,.12,Workshop.DARK)
	var spacing=(height-.19)/9.
	for j in 9:
		var y=.19+(j+.5)*spacing
		Workshop.plank(r,0,y,-.82,1.86,spacing-.012,.14,["975b36","aa6940"][j%2])
	for s in [-1,1]:
		Workshop.plank(r,.84*s,height*.5,0,.04,height,1.47,Workshop.DARK)
		Workshop.plank(r,.81*s,height*.5,-.82,.11,height,.2,Workshop.DARK)
		Workshop.plank(r,.61*s,height*.5,.74,.064,height,.08,Workshop.DARK)
		Workshop.plank(r,.61*s,.32,.74,.083,.29,.095,Workshop.SAND)
		Workshop.bar(r,[.73*s,.23,-.915],[0,height-.21,-.915],.065,Workshop.SAND)
	# Slatted transom and empty loading shelves.
	Workshop.plank(r,0,height-.41,-.72,1.18,.36,.05,Workshop.DARK)
	for j in 3:
		Workshop.plank(r,0,height-.51+j*.10,-.68,1.1,.05,.04,"7cafab")
	for j in (3 if key=="depot" else 2):
		var y=.217+j*.47
		Workshop.plank(r,0,y-.035,.75,1.68,.088,.055,Workshop.DARK)
	return r

static func company_trim(art,key,color):
	var store=Kit.STORE_SIZES.has(key)
	var height={"warehouse":1.91,"extension":1.64,"depot":2.17}.get(key,3.94)
	var scale_by=Kit.STORE_SIZES[key]/Vector3(1.94,2.24,1.9) if store else Vector3.ONE
	if store:
		var bay="island_bay_"+key
		if not Batch.cache.has(bay): Batch.store(bay,loading_bay(key,height))
		for part in Batch.install(art,bay,null): part.scale=scale_by
	# One shared band mesh per size. The paint is local to each instance.
	var band="island_band_"+key
	if not Batch.cache.has(band):
		var r=Node3D.new()
		for s in [-1,1]:
			if store:
				Workshop.plank(r,0,height-.09,s*.925,1.93,.14,.05,"ffffff")
				Workshop.plank(r,.956*s,height-.09,0,.05,.14,1.85,"ffffff")
			else:
				Workshop.plank(r,.98*s,height-.17,0,.04,.18,1.89,"ffffff")
		if not store: Workshop.plank(r,0,3.29,-.98,1.95,.16,.04,"ffffff")
		Batch.store(band,r)
	for part in Batch.install(art,band,null):
		part.name="CompanyTrim"
		part.scale=scale_by
		part.material_override=Art.mat(color.to_html(false))

static var landmarks={}
static func landmark(key,art):
	if not landmarks:
		var kit=preload("res://assets/models/village/landmark_kit.glb").instantiate()
		for item in kit.find_children("*","MeshInstance3D",true,false):
			landmarks[str(item.name)]=item.mesh
		kit.free()
	for id in (["chapel","bell"] if key=="church" else ["fountain","fountain_water"]):
		var piece=MeshInstance3D.new()
		piece.mesh=landmarks[id]
		if id=="bell": piece.position=Vector3(3.95,15.65,3.1)
		if id=="fountain_water":
			var water=ShaderMaterial.new()
			water.shader=preload("res://assets/shaders/village_fountain.gdshader")
			piece.material_override=water
		art.add_child(piece)

static func model(key,spec,host,tint=null,color=DEFAULT_PAINT,mask=31):
	var art=Node3D.new()
	host.add_child(art)
	var bounds=Vector3.ZERO
	if key in ["cottage","upper"]:
		bounds=Home.build(art,color,mask&15,bool(mask&16))
	elif key in ["doorway","house_wall","roof"]:
		Home.piece(art,color,{"doorway":1,"house_wall":2,"roof":16}[key])
	elif key=="cart":
		var cart=preload("res://scripts/town/vehicle_art.gd").new()
		art.add_child(cart)
		cart.setup("small")
		cart.animate(0.,0.,0.)
		cart.scale=Vector3.ONE*.48
	elif Ship.DIMENSIONS.has(key):
		var hull=MeshInstance3D.new()
		hull.mesh=Ship.model(key)
		hull.scale=Vector3.ONE*3./Ship.DIMENSIONS[key].z
		art.add_child(hull)
	elif key=="tree":
		# The existing plot already has a mound under the preview.
		plant(art,0)
	elif key=="dirt":
		plant(art,-1)
		var bed=MeshInstance3D.new()
		bed.name="Soil"
		bed.mesh=PlaneMesh.new()
		bed.mesh.size=Vector2(3.,3.)
		bed.position.y=.044
		art.add_child(bed)
		soil(art,0,0)
	elif spec:
		var d=Kit.get_def(KEYS.get(key,key))
		if d or key in ["church","fountain"]:
			if d: Kit.build_meshes(art,d,tint)
			else: landmark(key,art)
			if Kit.STORE_SIZES.has(key) or key=="tower": company_trim(art,key,color)
			var box=AABB()
			for node in art.find_children("*","MeshInstance3D",true,false):
				var xform=node.transform
				var cursor=node.get_parent()
				while cursor!=art:
					xform=cursor.transform*xform
					cursor=cursor.get_parent()
				var shape=xform*node.get_aabb()
				box=box.merge(shape) if box.has_volume() else shape
			var fit=minf(spec.w*2.77/maxf(.1,box.size.x),spec.h*2.77/maxf(.1,box.size.z))
			if key in ["wall","stone_wall","scrap_wall"]: fit=3./maxf(.1,box.size.x)
			if key=="road": fit=3./1.99
			art.scale=Vector3.ONE*minf(fit,2.1)
			if key in ["wall","stone_wall","scrap_wall"]: art.scale.y=1.
			art.position=-Vector3(box.get_center().x,box.position.y,box.get_center().z)*art.scale
			bounds=box.size*art.scale
			if Kit.STORE_SIZES.has(key) and not tint:
				var cargo=Node3D.new()
				cargo.name="Cargo"
				art.add_child(cargo)
				cargo.scale=Kit.STORE_SIZES[key]/Vector3(1.94,2.24,1.9)
				for j in (3 if key=="depot" else 2):
					for x in [-.52,0.,.52]:
						if not Batch.cache.has("island_case"):
							var single=Node3D.new()
							Workshop.packing_case(single,0.,0.,0.,.405)
							Batch.store("island_case",single)
						for crate in Batch.install(cargo,"island_case",null):
							crate.position=Vector3(x,.217+j*.47,.50)
							crate.hide()
	if tint:
		for mesh in art.find_children("*","GeometryInstance3D",true,false):
			mesh.material_override=tint
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return bounds

static func create(host,f,b):
	var game=host.g
	var site=BuildingBody.new()
	site.game=game
	site.firm=f
	site.site=b
	site.set_meta("firm_id",f.id)
	site.set_meta("building_id",b.id)
	host.add_child(site)
	site.position=game.land.point(f,b)
	site.rotation.y=game.land.yaw(f.id)+b.rot*PI*.5
	var bits=b.get("parts",31)
	var multi=b.key=="cottage" and (b.get("stories",0) or (f.has("buildings") and game.land.links(f,b,0)))
	var dimensions=Home.levels(site,game.land,f,b,f.color) if multi else model(b.key,game.land.specs[b.key],site,null,f.get("color",DEFAULT_PAINT),bits)
	if b.hp<=0:
		site.scale=Vector3(1,.17,1)
		if multi: site.collision_layer=0
	elif b.key=="cottage":
		if not multi: Home.collisions(site,bits&15,bool(bits&16))
	elif b.key not in ["road","dirt","park"]:
		var shape=CollisionShape3D.new()
		shape.shape=BoxShape3D.new()
		shape.shape.size=dimensions if b.key in ["wall","stone_wall","scrap_wall"] else (dimensions*Vector3(.84,.88,.84)).max(Vector3(.25,.2,.25))
		shape.position.y=shape.shape.size.y*.5
		site.add_child(shape)
	site.set_meta("height",dimensions.y)
	return site

static func health(site,b):
	if site.firm.id: return
	if b.hp>=b.max_hp:
		if site.tag: site.tag.hide()
		return
	if not site.tag:
		site.tag=Label3D.new()
		site.tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		site.tag.font_size=38
		site.tag.outline_size=8
		site.tag.modulate=Color("ffd969")
		site.tag.visibility_range_end=30.
		site.add_child(site.tag)
		site.tag.position.y=site.get_meta("height")+.5
	site.tag.text="Repair  ·  %d%%"%roundi(100.*b.hp/b.max_hp)
	site.tag.show()

static func icon(key,parent):
	var part={"upper":"wood_floor","cottage":"wood_floor","doorway":"wood_doorway","house_wall":"wood_window","roof":"metal_roof"}
	var piece=Kit.get_def(part.get(key,KEYS.get(key,key)))
	var view
	if piece or key in ["dirt","church","fountain"]:
		view=TextureRect.new()
		view.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		view.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if key in ["church","fountain"]:
			view.texture=preload("res://scripts/ui/journal_art.gd").plate("island/"+key,landmark_icon.bind(key),56,44,3)
		elif key=="dirt":
			view.texture=preload("res://scripts/ui/journal_art.gd").plate("island/plot",plot_icon,56,44,3)
		else:
			view.texture=load("res://scripts/ui/settlement_board.gd").Thumbs.of(piece,parent)
	elif Ship.DIMENSIONS.has(key):
		view=preload("res://scripts/ui/boat_icon.gd").new()
		view.kind=key
	elif key=="cart":
		view=preload("res://scripts/estate/haul_icon.gd").new()
	else:
		view=preload("res://scripts/ui/stock_plate.gd").new({"tree":"farm","expand":"stone","repair":"metal","remove":"wood"}.get(key,"farm"))
	view.custom_minimum_size.y=50
	view.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(view)

static func landmark_icon(key):
	if key=="church":
		return """<g stroke="#45281c" stroke-width="1.3"><path d="M9 39V23L23 13L38 23V39Z M34 39V11H47V39Z" fill="url(#linen)"/>
		<path d="M5 24L23 9L36 21V26L23 15L7 28Z M32 12L40 2L49 12Z" fill="#c85732"/>
		<path d="M18 39V29Q23 21 28 29V39Z M38 22V17Q41 12 44 17V22Z" fill="url(#oak)"/></g>"""
	return """<g stroke="#184450" stroke-width="1.5"><path d="M6 29Q28 19 50 29V36Q28 46 6 36Z" fill="url(#steel)"/>
	<ellipse cx="28" cy="29" rx="22" ry="5" fill="#5ecada"/><path d="M24 30L26 14H30L32 30Z M15 15Q27 31 41 15Z" fill="url(#linen)"/>
	<path d="M13 25Q18 -9 28 12Q40 -9 44 25M28 14V3" fill="none" stroke="#8edbfb" stroke-width="2.5"/></g>"""

static func plot_icon():
	return """<path d="M3 24L28 9L53 24V29L28 41L3 29Z" fill="url(#oak)" stroke="#442c22" stroke-width="2"/>
	<path d="M3 24L28 36L53 24L28 11Z" fill="#9b5433" stroke="#442c22"/>
	<path d="M10 23L29 13M17 26L36 16M24 30L43 20M31 32L48 23" stroke="#eeb06c" stroke-width="3"/>"""

static var earth={}
static func connections(dirt,b):
	var mask=0
	var cell=Vector2i(b.x,b.z)
	for i in 4:
		if dirt.has(cell+[Vector2i.RIGHT,Vector2i.LEFT,Vector2i.DOWN,Vector2i.UP][i]): mask|=1<<i
	return mask

static func soil(art,mask,rot):
	if not earth.has(mask):
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://scripts/island/soil.gdshader")
		mat.set_shader_parameter("edges",mask)
		earth[mask]=mat
	var bed=art.get_node("Soil")
	bed.rotation.y=-rot*PI*.5
	bed.material_override=earth[mask]

static func stock(site,n,cap):
	# Each visible crate represents one share of the occupied shelf space.
	var bay=site.get_child(0)
	if not bay.has_node("Cargo"): return
	var cargo=bay.get_node("Cargo")
	var slots=cargo.get_child_count()
	var count=ceili(float(n)*slots/maxi(1,cap))
	for i in slots: cargo.get_child(i).visible=i<count
