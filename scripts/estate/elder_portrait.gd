extends TextureRect
## Shared casting for the estate and its menus. Close-ups use the same bones,
## costumes and expressions as the people working on the map.
const Art=preload("res://scripts/town/town_art.gd")
const Rig=preload("res://scripts/anim/frontier_rig.gd")
const Audience=preload("res://scripts/anim/audience.gd")
const Details=preload("res://scripts/anim/cast_details.gd")
var person:Dictionary
var framing="head"
var live=false
var rig
var stage:SubViewport
var lens:Camera3D
var actor:Skeleton3D
var act:Audience

static func elder(i):
	var tint=Color(["216899","9d425b","25675d","8d493a","604981","146b81"][i%6])
	tint.a=.82
	return {"costume":"elder","livery":tint}

func _init():
	expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _light(tilt,yaw,tint,energy):
	var sun=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(tilt,yaw,0.)
	sun.light_color=Color(tint)
	sun.light_energy=energy
	stage.add_child(sun)

func _draw():
	if framing!="body":return
	# Feathered contact at the chief's feet on the illustrated ground plane.
	for i in 18:
		var radius=size.x*(.10+.010*i)
		draw_set_transform(Vector2(size.x*.5,size.y*.965),0.,Vector2(1,.16))
		draw_circle(Vector2.ZERO,radius,Color(.15,.063,.03,.024))
	draw_set_transform(Vector2.ZERO)

func _ready():
	set_process(false)
	if DisplayServer.get_name()=="headless":return
	stage=SubViewport.new()
	stage.own_world_3d=true
	stage.transparent_bg=true
	stage.msaa_3d=Viewport.MSAA_4X
	stage.size=Vector2i(192,192) if not live else Vector2i(360,360)
	if framing=="body":stage.size=Vector2i(400,560)
	if framing=="leader":stage.size=Vector2i(720,760)
	stage.render_target_update_mode=SubViewport.UPDATE_WHEN_VISIBLE if live else SubViewport.UPDATE_ONCE
	add_child(stage)
	lens=Camera3D.new()
	lens.projection=Camera3D.PROJECTION_ORTHOGONAL
	stage.add_child(lens)
	var env=Environment.new()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("c4d9fb")
	env.ambient_light_energy=.48
	lens.environment=env
	_light(-26,-40,"ffedda",1.18)
	_light(-9,58,"acd1ff",.33)
	_light(-26,138,"ffe0ae",1.80)
	actor=Art.person(person.costume,"")
	stage.add_child(actor)
	actor.rotation.y=.31 if framing!="body" else -.31
	if person.has("rival"):actor.rotation.y=[.30,-.29,.32][person.rival]
	rig=Rig.new()
	act=Audience.new()
	rig.portrait_expression=act.face
	stage.add_child(rig)
	rig.setup(actor)
	rig.remove_from_group("cast_rigs")
	rig.idles=false
	Details.dress(actor,person,rig)
	rig.fabric.set_instance_shader_parameter("day",.83)
	rig.fabric.set_instance_shader_parameter("portrait",2. if person.has("rival") else 1.)
	rig.fabric.set_instance_shader_parameter("livery",person.livery)
	rig.fabric.set_instance_shader_parameter("outfit",0.)
	rig.fabric.set_instance_shader_parameter("ribbon",0.)
	act.setup(rig,person,framing,rig.head_position())
	for j in 10:rig.update({"work_pose":act},.05)
	var eye=rig.head_position()
	lens.size=.635
	lens.position=Vector3(eye.x,eye.y-.011,3)
	if framing=="body":
		lens.size=eye.y+.41
		lens.position.y=lens.size*.47
	elif framing=="leader":
		lens.size=1.075
		lens.position.y=eye.y-.235
	texture=stage.get_texture()
	act.greet(rig)
	set_process(true)

func _process(delta):
	if not is_visible_in_tree():return
	var dt=minf(delta,.1)
	act.advance(rig,dt)
	rig.update({"work_pose":act},dt)

func speak(accepted):
	if live and act:act.answer(rig,accepted)
