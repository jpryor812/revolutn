extends RefCounted
## The left hand holds a cane pole, leaving the right free for a greeting.
const Art=preload("res://scripts/town/town_art.gd")
var pole:Node3D
var line:MeshInstance3D
var cork:Node3D
var visitor:=false
var attention:=0.
var rest:Vector3

func _init(body:Skeleton3D):
	pole=Node3D.new()
	body.add_child(pole)
	Art._tube(pole,.031,.009,3.8,"9b602f",Vector3.UP*1.52)
	Art._tube(pole,.038,.036,.55,"512e24",Vector3.DOWN*.09)
	for y in [-.37,.18,1.4,2.5,3.39]:
		Art._tube(pole,.036 if y<1 else .022,.034 if y<1 else .02,.054,"f6c65d",Vector3.UP*y)
	line=Art._tube(body,.007,.007,1.,"fff3c4",Vector3.ZERO,Vector3.ZERO,5)
	line.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cork=Art._tube(body,.086,.055,.24,"ed5424",Vector3.ZERO)
	Art._tube(cork,.06,.043,.09,"fff8d7",Vector3.UP*.13)
	rest=body.global_position+Vector3(.45,0,14.)
	rest.y=-.25

func apply(rig,dt:float):
	var t:float=rig.clock
	attention=lerpf(attention,float(visitor),1.-exp(-4.*dt))
	var bite:=pow(maxf(0.,cos(t*1.17)),18.)*(1.-attention)
	var axis:=Vector3(.10,.54+.05*sin(2.2*t)+.16*bite+.72*attention,1.).normalized()
	var grip:=Vector3(.24,1.12+.04*bite+.02*sin(t*1.7),.46)
	var palm:Basis=rig.hand_basis(1.,Vector3(-1,0,0),Vector3(0,-axis.z,axis.y))
	rig._solve(13,rig._hold(1.,grip,palm,.037),Vector3(.68,-.7,-.38),palm)
	rig.close_hand(1,palm,1.,1.,.037)
	pole.transform=Transform3D(Basis(Quaternion(Vector3.UP,axis)),grip)
	cork.global_position=rest+Vector3(.17*sin(t),.04*sin(3.3*t)-.13*bite,.14*cos(1.6*t))
	var tip:=pole.transform*Vector3.UP*3.42
	var cord:=cork.position-tip
	line.transform=Transform3D(Basis(Quaternion(Vector3.UP,cord.normalized())).scaled_local(Vector3(1,cord.length(),1)),tip+.5*cord)
