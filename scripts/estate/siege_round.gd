extends RefCounted
## A shell owns its ground warning. Both sample one saved clock so pausing,
## time dilation and reloading leave exactly the same time to dodge.
const Sfx=preload("res://scripts/fx/sfx.gd")
const Fruit=preload("res://scripts/fx/banana_fx.gd")
var state:Dictionary
var origin:Vector3
var landing:Vector3
var stage:Node3D
var shell:Node3D
var tail:MeshInstance3D
var dial:Node3D
var numbers:Label3D
var glow:StandardMaterial3D

func _init(host,f,radius):
	state=f
	origin=Vector3(f.start[0],f.start[1],f.start[2])
	landing=Vector3(f.end[0],f.end[1],f.end[2])
	stage=Node3D.new()
	host.add_child(stage)
	stage.global_position=landing
	glow=StandardMaterial3D.new()
	glow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.emission_enabled=true
	glow.emission=Color("ff1b04")
	glow.emission_energy_multiplier=.65
	# Segmented boundary and contracting fuse circle. A low ring keeps the
	# player readable on the inside while the timer remains visible over roofs.
	_ring(stage,radius,.255,26)
	dial=Node3D.new()
	stage.add_child(dial)
	_ring(dial,radius,.135,12)
	numbers=Label3D.new()
	stage.add_child(numbers)
	numbers.position=Vector3.UP*2.85
	numbers.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	numbers.modulate=Color("ff8c52")
	numbers.outline_size=8
	numbers.no_depth_test=true
	numbers.pixel_size=.001
	numbers.fixed_size=true
	numbers.font_size=26
	shell=Node3D.new()
	stage.add_child(shell)
	var payload=MeshInstance3D.new()
	shell.add_child(payload)
	payload.mesh=Fruit.banana()
	payload.scale=Vector3.ONE*3.6
	tail=MeshInstance3D.new()
	shell.add_child(tail)
	var trail=CylinderMesh.new()
	trail.radial_segments=6
	trail.rings=1
	trail.bottom_radius=.22
	trail.top_radius=.004
	trail.height=4.2
	tail.mesh=trail
	tail.rotation.x=PI*.5
	tail.position=Vector3.BACK*2.25
	tail.material_override=glow
	update(0.)

func _ring(parent,radius,width,count):
	var mesh=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var a=Vector3.FORWARD.rotated(Vector3.UP,TAU*i/count)
		var b=Vector3.FORWARD.rotated(Vector3.UP,TAU*(i+.85)/count)
		for v in [a*radius,b*radius,b*(radius-width),a*radius,b*(radius-width),a*(radius-width)]:
			mesh.add_vertex(v)
	var ring=MeshInstance3D.new()
	glow.cull_mode=BaseMaterial3D.CULL_DISABLED
	ring.mesh=mesh.commit()
	ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.material_override=glow
	ring.position=Vector3.UP*.18
	parent.add_child(ring)

func update(dt):
	var f=clampf(1.-state.remaining/state.duration,0.,1.)
	var arc=maxf(23.,origin.distance_to(landing)*.285)
	var position=origin.lerp(landing,f)+Vector3.UP*arc*4.*f*(1.-f)
	var velocity=landing-origin+Vector3.UP*arc*4.*(1.-2.*f)
	shell.global_position=position
	# Don't draw a full-length streak back through the gun at launch.
	tail.scale.y=clampf(origin.distance_to(position)/4.2,.01,1.)
	tail.position.z=.15+2.1*tail.scale.y
	shell.look_at(position+velocity,Vector3.RIGHT if absf(velocity.normalized().y)>.99 else Vector3.UP)
	dial.scale=Vector3.ONE*maxf(.01,1.-f)
	dial.rotation.y=f*PI
	numbers.text="▼  %.1f s"%maxf(0.,state.remaining)
	glow.albedo_color=Color("ff3517").lerp(Color("ffcc45"),.5+.5*sin(31.*f))
	if state.remaining<=1. and state.remaining+dt>1.:
		Sfx.play(stage,"whiz",landing+Vector3.UP*2.,4.,.01,70.)

func clear():
	stage.hide()
	stage.queue_free()
