extends SceneTree
## Windowed art contact sheets. Run in a disposable project, no game or save required.
const Ships=preload("res://scripts/world/industrial_ships.gd")
const Catalog=preload("res://scripts/build/piece_catalog.gd")
const Weapons=preload("res://scripts/combat/weapon_models.gd")
const Town=preload("res://scripts/town/town_art.gd")
const SHEETS={
	"structures":["wood_wall","wood_doorway","wood_window","scrap_wall","barricade","stone_wall","guard_tower","wood_floor","metal_roof"],
	"facilities":["bed","workbench","stairs","water_pump","balcony","extension","ice_hold","butcher","hut_b"],
	"props":["horse_cart","horse","banana_bunch","hoe","cane","sapling","banana_shot","pier","steamship"],
	"fleet":["boat_schooner","boat_coaster","freighter","liner"],
	"works":["warehouse","depot","icehouse","rack","industrial","vents","research_bench","compost","generator"],
	"shops":["stand","rum","canoe","chips","arms","bakery","peeler","coop","dairy"],
	"services":["radio_post","well_house","purifier","mortar","hand_peel","auto_peel","pitch","park","road"],
	"crop":["banana_plant_0","banana_plant_1","banana_plant_2","banana_plant_3","banana_crate","hut_a","banana_revolver","banana_rifle","banana_peel"],
	"cast":["player","soldier_a","officer","soldier_b"]
}
func _initialize(): run.call_deferred()

func specimen(id):
	var model=Node3D.new()
	var dir="res://assets/models/"
	if id in ["banana_revolver","banana_rifle"]:
		model.add_child(Weapons.make("38_revolver" if id=="banana_revolver" else "hunting_rifle"))
	elif id.begins_with("banana_plant_"):
		for piece in Town.plant_parts(int(id.right(1))):
			var plant=MeshInstance3D.new()
			plant.mesh=piece[0]
			plant.transform=piece[1]
			plant.material_override=piece[2]
			model.add_child(plant)
	elif id in ["freighter","liner","boat_schooner","boat_coaster"]:
		var m=MeshInstance3D.new()
		m.mesh=preload("res://scripts/world/village.gd").mesh_of(id if id.begins_with("boat_") else "boat_"+id)
		model.add_child(m)
	else:
		for path in ["characters/cast/"+id+".scn","characters/"+id+".scn","village/"+id+".glb","weapons/"+id+".glb","props/"+id+".glb"]:
			if ResourceLoader.exists(dir+path):
				model.add_child(load(dir+path).instantiate())
				return model
		assert(not Catalog.get_def(id).is_empty(),str(id))
		Catalog.build_meshes(model,Catalog.get_def(id))
	return model

func run():
	root.msaa_3d=Viewport.MSAA_4X
	var camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=9
	camera.position.z=30
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("b9d8cf")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("fff6e9")
	env.ambient_light_energy=.43
	camera.environment=env
	root.add_child(camera)
	var sun=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-48,35,0)
	sun.light_energy=.87
	sun.shadow_enabled=true
	root.add_child(sun)
	var pages=SHEETS.duplicate(true)
	for row in range(1,4):
		var variants=[]
		for item in Catalog.menu(row): variants.append(item.id)
		pages[Catalog.MATERIALS[row].to_lower()]=variants
	pages["village"]=["cottage","metal_wall","soldier_c","villager_a"]
	for sheet in pages:
		var group=Node3D.new()
		root.add_child(group)
		var cols=2 if pages[sheet].size()==4 else (4 if pages[sheet].size()>9 else 3)
		for i in pages[sheet].size():
			var id=pages[sheet][i]
			var model=specimen(id)
			group.add_child(model)
			model.rotation_order=EULER_ORDER_XYZ
			model.rotation_degrees=Vector3(16 if sheet=="fleet" else 21,-64 if sheet=="fleet" or id in ["banana_revolver","banana_rifle"] else (-125 if id in ["hand_peel","auto_peel","mortar"] else -32),0)
			var bounds=AABB()
			for m in model.find_children("*","MeshInstance3D",true,false):
				if not m.visible or not m.mesh: continue
				var b=m.global_transform*m.get_aabb()
				bounds=b if bounds.size==Vector3.ZERO else bounds.merge(b)
			assert(bounds.size.length()>0,str(id))
			var s=minf(12.6/bounds.size.x,6.45/bounds.size.y)/cols
			model.scale=Vector3.ONE*s
			var x=(i%cols+.5)/cols
			var y=(floori(i/float(cols))+.5)/cols
			model.position=Vector3((x-.5)*14.4,(.5-y)*9+.4/cols,0)-bounds.get_center()*s
			var title=Label.new()
			group.add_child(title)
			title.text=id.split("__")[0].replace("_"," ").to_upper()
			if "__" in id: title.text=sheet.to_upper()+"  /  "+title.text.trim_prefix("WOOD ").trim_prefix("STONE ").trim_prefix("METAL ")
			title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			title.size=Vector2(1440./cols,32)
			title.position=Vector2(x*1440-title.size.x*.5,y*900+450./cols-38)
			title.add_theme_color_override("font_color",Color("163f41"))
		for f in 4: await process_frame
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			print(sheet," saved ",root.get_texture().get_image().save_png("res://studio_"+sheet+".png"))
		group.free()
	quit()
