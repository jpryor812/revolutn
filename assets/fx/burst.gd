extends Node3D
## World-space one-shot. Local -Z is the outgoing direction or surface normal.
## Add to a stationary parent. Set distance_m before adding the tracer.
@export var effect: String
@export var distance_m:=12.
var _age:=0.
var _end:=0.
var _layers: Array[ShaderMaterial]=[]
var _light: OmniLight3D
var _peak:=0.
var _rng:=RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed=get_instance_id()
	match effect:
		"alien_hit":
			_layer(3,1,"dfbfff",.11,.29,0.,0.,0.,5.)
			_layer(2,11,"ce8aff",.23,.017,2.4,1.3,3.,3.,5.)
		"alien_blood":
			_layer(0,7,"6123819a",.41,.44,1.6,1.15,.6)
			_layer(1,23,"8a3487",.49,.025,3.5,1.18,9.,.93,2.6)
			_layer(2,6,"d884ff",.31,.012,2.,.8,7.,2.2,2.4)
		"alien_death":
			_layer(3,1,"cfa9ff",.17,.71,0.,0.,0.,4.)
			_layer(0,11,"4328567c",1.22,.66,2.4,2.8,-.41)
			_layer(2,31,"b885ff",.96,.023,1.96,3.,-1.17,2.7,2.5)
		"muzzle_rifle","muzzle_revolver":
			var rifle:=effect=="muzzle_rifle"
			_layer(3,1,"ffb144",.062,.43 if rifle else .32,0.,0.,0.,5.7)
			_layer(2,5,"ffdb8d",.074,.033,3.6 if rifle else 2.4,.43,0.,5.,4.3)
			_layer(5,9 if rifle else 7,"cdc9be52",1.52 if rifle else 1.21,.81 if rifle else .65,3.1,.86,-.36)
			_lamp(3.8 if rifle else 2.6)
		"scout_discharge":
			_layer(3,1,"ffe7a0",.079,.36,0.,0.,0.,5.3)
			_layer(2,6,"ffd75a",.147,.019,3.5,.72,1.5,3.2,4.4)
			_layer(5,6,"d8d2b452",1.25,.60,2.85,.81,-.29)
			_lamp(1.6)
		"tracer":
			_layer(4,1,"ffcf78",.072,.019,maxf(.01,distance_m),0.,0.,5.)
		"fall_dust":
			_layer(0,11,"bda37773",1.09,.87,2.2,1.48,.23)
		"step":
			_layer(0,5,"be996141",.57,.31,1.21,.67,-.09)
		"skid":
			_layer(0,6,"b7926164",.79,.55,1.83,.77,-.14)
		"wall_dust":
			_layer(0,19,"ba99768a",1.25,1.23,1.9,1.37,.47)
			_layer(1,28,"896945",.68,.055,3.7,1.48,10.2,1.,1.7)
		"impact_dirt":
			_layer(0,10,"b18964ae",1.09,.83,1.63,1.34,.18)
			_layer(1,14,"62442c",.43,.033,2.9,1.32,9.8)
		"impact_wood":
			_layer(0,5,"bb926b90",.83,.53,1.1,1.25,0.)
			_layer(1,16,"da9958",.46,.017,3.1,1.26,8.9,.94,5.)
		"impact_stone":
			_layer(0,8,"ada89db4",.91,.68,1.85,1.4,.28)
			_layer(1,13,"938473",.42,.047,3.2,1.37,9.8,1.,1.4)
		"impact_metal":
			_layer(2,22,"ffab46",.34,.013,5.3,1.44,7.,6.,9.)
			_layer(3,1,"fff5c7",.083,.22,0.,0.,0.,6.)
			_layer(0,3,"a6a3a379",.35,.33,1.3,.78,-.6)

func _lamp(energy: float) -> void:
	_peak=energy
	_light=OmniLight3D.new()
	_light.shadow_enabled=false
	_light.light_color=Color("ffaa54")
	_light.light_energy=energy
	_light.omni_range=4.
	add_child(_light)

# One MultiMesh draw per layer. No particle nodes, tweens or timers per fleck.
func _layer(kind: int, count: int, color: String, span: float, width: float, speed: float,
		cone: float, gravity: float, power:=1., stretch:=1.) -> void:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=QuadMesh.new()
	mm.instance_count=count
	for i in range(count):
		var azimuth:=_rng.randf()*TAU
		var theta:=acos(lerpf(1.,cos(cone),_rng.randf()))
		var dir:=Vector3(sin(theta)*cos(azimuth),sin(theta)*sin(azimuth),-cos(theta))
		var v:=dir*speed*(1. if kind==4 else _rng.randf_range(.36,1.))
		mm.set_instance_transform(i,Transform3D.IDENTITY)
		mm.set_instance_custom_data(i,Color(v.x,v.y,v.z,_rng.randf()))
	var layer:=MultiMeshInstance3D.new()
	layer.multimesh=mm
	layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.custom_aabb=AABB(Vector3(-4,-4,-4),Vector3(8,8,8)).expand(Vector3.FORWARD*speed)
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://assets/fx/burst.gdshader")
	mat.set_shader_parameter("kind",kind)
	mat.set_shader_parameter("span",span)
	mat.set_shader_parameter("diameter",width)
	mat.set_shader_parameter("stretch",stretch)
	mat.set_shader_parameter("gravity",gravity)
	mat.set_shader_parameter("power",power)
	mat.set_shader_parameter("tint",Color(color))
	layer.material_override=mat
	_layers.append(mat)
	add_child(layer)
	_end=maxf(_end,span)

func _process(delta: float) -> void:
	_age+=delta
	for layer in _layers:
		layer.set_shader_parameter("age",_age)
	if _light:
		_light.light_energy=_peak*pow(maxf(0.,1.-_age/.079),2.)
		_light.visible=_age<.079
	if _age>=_end:
		queue_free()
