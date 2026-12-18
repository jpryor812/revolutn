extends SceneTree
## Standalone asset inspection; never loads gameplay or alters the saved world.
func _init() -> void:
	call_deferred("review")

func review() -> void:
	root.size=Vector2i(1280,800)
	var stage:=Node3D.new()
	root.add_child(stage)
	var env:=WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color("343b40")
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color("b2c7df")
	env.environment.ambient_light_energy=.4
	env.environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	stage.add_child(env)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-55,-25,0)
	sun.light_color=Color("fff0d8")
	sun.light_energy=1.35
	sun.shadow_enabled=true
	stage.add_child(sun)
	var ids:=["wood_wall","wood_doorway","wood_window","wood_floor","metal_roof","bed","workbench"]
	var positions:=[Vector3(-3.0,0,-1.8),Vector3(0,0,-1.8),Vector3(3.0,0,-1.8),Vector3(-4,0,2),Vector3(-1.4,0,2),Vector3(1.25,0,2),Vector3(3.6,0,2)]
	for i in range(ids.size()):
		var model: Node3D=load("res://assets/models/pieces/"+ids[i]+".glb").instantiate()
		model.position=positions[i]
		stage.add_child(model)
		var label:=Label3D.new()
		label.text=ids[i]
		label.font_size=32
		label.pixel_size=.008
		label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		label.position=positions[i]+Vector3(0,.08,1.15)
		stage.add_child(label)
		var tagged:=false
		for node in [model]+model.find_children("*","",true,false):
			var extras: Dictionary=node.get_meta("extras",{})
			if (node.get_meta("piece_id","")==ids[i] and node.has_meta("salvage")) or (extras.get("piece_id","")==ids[i] and extras.has("salvage")):
				tagged=true
		print("PIECE_TAG ",ids[i]," ",tagged)
		assert(tagged,"Missing exported piece metadata")
	var floor_mesh:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(30,25)
	floor_mesh.mesh=plane
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("666054")
	floor_mesh.material_override=mat
	floor_mesh.position.y=-.02
	stage.add_child(floor_mesh)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=10.5
	stage.add_child(camera)
	camera.position=Vector3(5,7,12)
	camera.look_at(Vector3(0,.7,.1))
	camera.make_current()
	await create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	var result:=root.get_texture().get_image().save_png("user://pieces-godot.png")
	print("PIECE_REVIEW_CAPTURE ",result)
	quit()
