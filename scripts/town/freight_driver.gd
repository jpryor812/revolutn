extends "res://scripts/anim/frontier_rig.gd"
## Pose the assigned citizen on the actual saddle, bench or footplate.
## Vehicle space is +Z forward. Work locally so neither IK nor the reins
## can lag a vehicle while its parent is advancing around a bend.
const Art=preload("res://scripts/town/town_art.gd")
const SEATS={"pack":Vector3(0,1.4,-.047),"small":Vector3(0,1.145,.125),
	"large":Vector3(0,1.145,.59),"truck":Vector3(.35,1.26,.45),"train":Vector3(.48,2.02,-1.94)}

var kind:String
var team:Array
var bridles:Array[Node3D]=[]
var handles:Array
var reins:MultiMesh
var grips:=[Vector3.ZERO,Vector3.ZERO]
var _elapsed:=0.
var _heading:=0.
var _steer:=0.
var _motion:=0.
var _phase:=0.

func mount(who:Dictionary,vehicle:String,animals:Array,controls:Array):
	name="Driver"
	kind=vehicle
	team=animals
	handles=controls
	position=SEATS[kind]
	var actor=Art.person(who.get("art","villager_a"),who.get("tint",""))
	add_child(actor)
	actor.scale=Vector3.ONE*float(actor.get_meta("stature",1.))
	actor.name="Crew"
	actor.set_meta("employee",who.id)
	if team:
		for animal in team:
			bridles.append(animal.get_parent().find_child("neck",true,false))
		var leather=CylinderMesh.new()
		leather.top_radius=.012
		leather.bottom_radius=.012
		leather.radial_segments=5
		leather.rings=0
		leather.height=1.
		leather.material=Art.mat("48291f")
		reins=MultiMesh.new()
		reins.transform_format=MultiMesh.TRANSFORM_3D
		reins.mesh=leather
		reins.instance_count=4
		var lines=MultiMeshInstance3D.new()
		lines.multimesh=reins
		lines.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lines)
	idles=false
	setup(actor)
	if who.has("livery"):
		preload("res://scripts/anim/cast_details.gd").dress(actor,who,self)
		fabric.set_instance_shader_parameter("livery",who.livery)
	# Coat physics use the feet as a floor. Fold the loose ends
	# behind a fixed seat so fabric cannot fly up on a freight teleport.
	cloth=null
	_head_at=Vector3.INF
	clock=float(hash(who.id)%289)*.031
	_heading=get_parent().rotation.y
	travel(0.,0.)

func travel(dt:float,speed:float):
	var camera=get_viewport().get_camera_3d()
	var d2:=global_position.distance_squared_to(camera.global_position) if camera else 0.
	if d2>=96.*96.:
		hide()
		return
	var resuming=not visible
	if resuming:
		show()
		_elapsed=0.
		_heading=get_parent().rotation.y
		_head_at=Vector3.INF
	_elapsed+=dt
	if not resuming and dt>0. and d2>24.*24. and _elapsed<(.15 if d2>48.*48. else .066):return
	dt=minf(.15,_elapsed)
	_elapsed=0.
	var heading:float=get_parent().rotation.y
	var rate=angle_difference(_heading,heading)/maxf(.001,dt)
	_heading=heading
	_steer=lerpf(_steer,clampf(rate,-1.,1.),1.-exp(-5.*dt))
	_motion=lerpf(_motion,smoothstep(.0,2.,absf(speed)),1.-exp(-6.*dt))
	clock+=dt
	_phase=fposmod(_phase+dt*minf(7.,absf(speed))*1.7,TAU)
	_daylight(dt)
	_breathing=sin(2.15*clock)
	_blink_left-=dt
	if _blink_left<0.:_blink_left=3.73+sin(clock)
	_blink=smoothstep(0.,.079,_blink_left)*(1.-smoothstep(.105,.166,_blink_left))
	var phase:float=team[0].cycle*TAU if team else _phase
	var swing=sin(phase)*_motion
	var bounce=sin(phase*2.)*_motion
	var riding=kind=="pack"
	var seat=Vector3(.012*swing,.109,0.)
	if riding:
		seat.y+=.041*absf(swing)-.009*_motion
		seat.z+=.012*bounce
	else:seat.y+=.004*bounce
	var lean=.105+.07*_motion+.028*bounce
	var glance=.35*_steer+(.24-.175*_motion)*sin(clock*.92)
	if kind=="train" and speed<0.:
		# Look back along the cars while shunting.
		glance+=.76*_motion*smoothstep(-.6,.5,sin(clock*1.12))
	pose[0]=Transform3D(Basis(Vector3.RIGHT,-.04),seat)
	pose[1]=Transform3D(Basis.from_euler(Vector3(lean,glance*.29,-.029*swing-.07*_steer)),_joint(1))
	pose[2]=Transform3D(Basis.from_euler(Vector3(.068+.027*_breathing,glance,-.016*swing)),_joint(2))
	pose[17].origin=_joint(17)
	if kind=="truck":
		handles[0].basis=Basis(Vector3.RIGHT,.61)*Basis(Vector3.BACK,-.48*_steer+.044*swing)
	elif kind=="train":
		handles[0].rotation.x=-.14+.22*_motion
		handles[1].rotation.x=.03-.18*_motion
	for j in 2:
		var side=float(2*j-1)
		var i=3+7*j
		var foot=Vector3(side*.167,-.307,.434)
		var knee=Vector3(side*.19,.38,1.)
		if riding:
			foot=Vector3(side*.39,-.52,.21)
			knee=Vector3(side*.68,.48,.61)
		elif kind=="train":foot.y=-.432
		elif kind=="truck":foot.z=.487
		_solve(i,foot/sk.scale.y,knee,Basis.from_euler(Vector3(-.085,.11*side,0.)))
		var hem:=Basis(Vector3.BACK,side*.21)
		if sk.has_meta("skirt") and not riding:
			# Follow the seated thigh, then let the lower hem drop over the knees.
			hem=Basis.from_euler(Vector3(-1.21+.016*bounce,.055*side,.09*side))
		pose[i+6]=Transform3D(hem,_joint(i+6))
		var grip=Vector3(side*.166,.365+.022*bounce,.413-.026*side*swing)
		var palm=hand_basis(side,Vector3(-side,.08,.06),Vector3(0,-.28,1.))
		var radius=.012
		if kind=="truck":
			var wheel:Transform3D=handles[0].transform
			grip=wheel*Vector3(.171*side,.081,0.)-position
			palm=hand_basis(side,wheel.basis*Vector3(-side,-.44,0),wheel.basis.z)
			radius=.018
		elif kind=="train":
			grip=handles[j].transform*Vector3(0,.52,0)-position
			palm=hand_basis(side,Vector3.DOWN,Vector3.BACK)
			radius=.035
		else:
			_tether(j,side,grip)
		grips[j]=grip
		_solve(i+3,_hold(side,grip/sk.scale.y,palm,radius),Vector3(side*.65,-.7,-.45),palm)
		fingers_pose(j,palm,1.,0.)
	_dress(dt,pose[2].basis.z)
	if sk.has_meta("skirt") and not riding:
		for key in ["RTail","LTail"]:
			if not _extra.has(key):continue
			var tail:int=_extra[key]
			pose[tail].basis=Basis(Vector3.RIGHT,-.29+.03*swing)
	apply_pose()

func _tether(j:int,side:float,grip:Vector3):
	var neck=bridles[mini(j,bridles.size()-1)]
	var bit=to_local(neck.to_global(Vector3(side*.142,.302,.676)))
	var bend=(grip+bit)*.5
	bend.y-=.035+.066*(1.-_motion)
	bend.x+=side*.11
	reins.set_instance_transform(2*j,_strap(grip,bend))
	reins.set_instance_transform(2*j+1,_strap(bend,bit))

func _strap(a:Vector3,b:Vector3)->Transform3D:
	var axis=b-a
	var basis=Basis(Quaternion(Vector3.UP,axis.normalized()))
	basis.y*=axis.length()
	return Transform3D(basis,(a+b)*.5)
