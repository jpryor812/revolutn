extends RefCounted
## Share finishes across camps. Small fittings drop out before the tents.
const Art=preload("res://scripts/town/town_art.gd")
const Canvas=preload("res://assets/shaders/trail_canvas.gdshader")
static var cloth:={}
static var wood:StandardMaterial3D

static func canvas(piece:MeshInstance3D,color:String,flag:=false):
	var key=color+str(flag)
	if not cloth.has(key):
		var mat:=ShaderMaterial.new()
		mat.shader=Canvas
		mat.set_shader_parameter("dye",Color(color))
		mat.set_shader_parameter("pennant",flag)
		cloth[key]=mat
	piece.material_override=cloth[key]
	piece.visibility_range_end=135.

static func planks(piece:MeshInstance3D):
	if not wood:
		wood=StandardMaterial3D.new()
		wood.albedo_texture=preload("res://assets/textures/pieces/weathered_brown_planks_diff_1k.jpg")
		wood.normal_enabled=true
		wood.normal_texture=preload("res://assets/textures/pieces/weathered_brown_planks_nor_gl_1k.jpg")
		wood.normal_scale=.55
		wood.uv1_triplanar=true
		wood.uv1_scale=Vector3.ONE*.52
	piece.material_override=wood
	piece.visibility_range_end=80.

static func tent(host,color):
	planks(Art._box(host,Vector3(3.72,.14,4.5),"805434",Vector3(0,.07,0)))
	Art._tube(host,.08,.08,4.8,"60412f",Vector3(0,2.58,0),Vector3(PI/2,0,0))
	for side in [-1,1]:
		var roof=Art._box(host,Vector3(.09,3.4,4.6),color,Vector3(side,1.24,0))
		roof.rotation.z=side*.67
		canvas(roof,color)
		Art._box(host,Vector3(.12,.13,4.7),"d0a267",Vector3(2*side,.08,0))
		Art._tube(host,.065,.055,3.24,"936039",Vector3(.96*side,1.28,2.32),Vector3(0,0,side*.63)).visibility_range_end=48.
	# Low cot and a folded blanket leave the entrance open.
	Art._box(host,Vector3(.76,.22,1.88),"c7a771",Vector3(1.,.27,-.75)).visibility_range_end=40.
	Art._box(host,Vector3(.8,.1,.72),"405957",Vector3(1.,.43,-.24)).visibility_range_end=40.

static func fire(host,lit:bool):
	for i in 7:
		var angle:=TAU*i/7
		var p:=Vector3(cos(angle)*.63,.12,sin(angle)*.63)
		Art._tube(host,.28,.19,.28,["625a51","827463","544d49"][i%3],p,Vector3(.1,angle,.13),6).visibility_range_end=49.
	for i in 3:
		Art._tube(host,.105,.09,1.08,"493028",Vector3(0,.17+i*.085,0),Vector3(PI/2,i*1.9,0)).visibility_range_end=49.
	if not lit: return
	var glow:=OmniLight3D.new()
	host.add_child(glow)
	glow.position.y=1.1
	glow.light_color=Color("ff9d49")
	glow.light_energy=2.3
	glow.omni_range=5.4
	glow.distance_fade_enabled=true
	glow.distance_fade_begin=27.
	glow.distance_fade_length=11.
	glow.shadow_enabled=false
	for i in 3:
		var flame=Art._tube(host,.24 if i==1 else .16,.015,.83 if i==1 else .55,"ffad29",Vector3((i-1)*.2,.54,0),Vector3(0,0,(1-i)*.32),6)
		var mat:=StandardMaterial3D.new()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color=Color("ff8623" if i==0 else "ffdc63")
		flame.material_override=mat
		flame.visibility_range_end=64.
		var pulse=flame.create_tween().set_loops()
		pulse.tween_property(flame,"scale:y",.62,.19+i*.07)
		pulse.tween_property(flame,"scale:y",1.08,.27)

static func gear(host:Node3D,army:bool):
	for i in 2:
		var p=Vector3(i*.8,.44,0.)
		Art._tube(host,.34,.34,.88,"896040",p).visibility_range_end=48.
		for d in [-.28,.28]:
			Art._tube(host,.365,.365,.074,"3d423d",p+Vector3.UP*d).visibility_range_end=40.
	if army:
		planks(Art._box(host,Vector3(1.6,.18,.52),"75452c",Vector3(.4,1.,0)))
	else:
		Art._tube(host,.14,.2,.24,"3f504c",Vector3(0,.99,0)).visibility_range_end=40.
