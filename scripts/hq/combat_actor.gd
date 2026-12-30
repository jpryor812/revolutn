extends Node3D
## Light actor host for the existing cast. Movement and targeting run independently
## of the pose budget, so distant combat has the same rules.
const Rig=preload("res://scripts/anim/frontier_rig.gd")
const Art=preload("res://scripts/town/town_art.gd")
var rig
var label:Label3D
var hp=100
var person={}
var enemy=false
var hero=false
var armed=false
var cooldown=0.
var cycling_rifle=false
var down=0.
var recoil=0.
var slow=0.
var tower=false
var turret={}
var aim=Vector3.ZERO
var velocity=Vector3.ZERO
var pose_dt=0.
var slot=0
var column_lane=0.
# A carrier stays targetable until they actually cross the escape line.
var support=false
var looter=false
var exit_point=Vector2.ZERO
var captive
var carrier
var lift_until=0.
var carrying_crate=false
var fetch
var fetch_until=0.
var last_goal=Vector2.INF
var gun
var route=PackedVector2Array()
var blocked=false
var tracking_founder=false
var tactics=preload("res://scripts/hq/field_tactics.gd").new()
var flinch=0.
var knockout
var fleeing=false
var escape_time=0.
var birds: Array[MeshInstance3D]=[]
static var gull: ArrayMesh
const Knockout=preload("res://scripts/town/knockout.gd")
const Soldier=preload("res://scripts/combat/alien.gd")

func outfit(who,index=0,p={}):
	slot=index
	person=p
	enemy=who=="soldier"
	hero=who=="player"
	armed=who in ["player","guard","soldier"] or p.get("gun","")!=""
	var body
	if hero:body=Art.person("cast/player","")
	elif who=="matriarch":body=Art.person("elder","")
	elif enemy:body=Art.person("cast/soldier_"+"abc"[index%3],"")
	else:body=Art.person(preload("res://scripts/town/recruit_portrait.gd").costume(p),"")
	var host=self
	if hero:
		host=Node3D.new()
		host.name="BodyModel"
		add_child(host)
	host.add_child(body)
	body.rotation.y=PI
	body.scale=Vector3.ONE*1.05
	rig=Rig.new()
	host.add_child(rig)
	rig.setup(body,enemy)
	if not hero and not enemy:
		preload("res://scripts/anim/cast_details.gd").dress(body,p,rig)
		rig.fabric.set_instance_shader_parameter("livery",preload("res://scripts/town/recruit_portrait.gd").livery(p))
	if hero and rig.cloth:rig.cloth.fitted=true
	rig.idles=not armed
	if hero:rig.set_gun("38_revolver")
	elif armed and not enemy:rig.set_gun(p.get("gun","hunting_rifle"))
	if not hero:
		label=Label3D.new()
		label.font_size=24
		label.position.y=2.35
		label.outline_size=6
		label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		label.modulate=Color("ff8572") if enemy else Color("8cf7ba")
		label.text="▼" if enemy else p.name
		label.pixel_size=.008 if enemy else .005
		label.visibility_range_end=125. if enemy else 28.
		add_child(label)
	if enemy:add_to_group("aliens")
	hp=2 if enemy else 100
	aim=position+Vector3(0,1.5,-30)

func aim_point():return global_position+Vector3.UP*1.2
func is_alive():return hp>0

func knock(push=Vector3.ZERO):
	if enemy:
		# Use the original soldier's hatless fall, chirps and quick rise. Never
		# replace the downed actor with loot or allow a second hit on it.
		remove_from_group("aliens")
		rig.set_gun("")
		armed=false
		rig.fabric.set_instance_shader_parameter("outfit",-1.)
		rig.bareheaded=true
		rig.extinguish()
		if push.is_zero_approx():push=global_basis.z
		var side=1. if slot%2 else -1.
		knockout=Knockout.start(self,rig,push,velocity,Soldier.DOWN_TIME-Knockout.FALL_TIME-1.15,side)
		knockout.quick_rise=true
		knockout.set_physics_process(false)
		knockout.up.connect(_run_home)
		route.clear()
		recoil=0.
		slow=0.
		flinch=0.
	elif not rig.is_down(): rig.knock_out(global_basis.z)
	if person:
		person.status="down"
		label.show()
		label.text="E   •   "+person.name
		label.modulate=Color("ffbf50")
		label.visibility_range_end=120.
	elif label: label.hide()
	velocity=Vector3.ZERO

func _run_home():
	knockout=null
	fleeing=true
	rig.set_mood("hurt",.7)

func stagger(dt):
	down+=dt
	knockout.advance(dt)
	# Tiny gulls circle the actual head, including face-down and seated falls.
	var dizzy=down>=1.35 and down<2.84 and not fleeing
	if not dizzy:
		for bird in birds:bird.queue_free()
		birds.clear()
		return
	if not birds:
		if not gull:gull=preload("res://scripts/town/harbor_life.gd").make_gull()
		for i in 3:
			var bird=MeshInstance3D.new()
			bird.mesh=gull
			bird.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bird.visibility_range_end=54.
			add_child(bird)
			birds.append(bird)
	var head=rig.sk.to_global(rig.pose[2].origin)
	for i in birds.size():
		var angle=down*4.2+TAU*i/3.
		var bird=birds[i]
		bird.global_position=head+Vector3(.38*cos(angle),.58+.05*sin(angle*3.+i),.38*sin(angle))
		bird.global_rotation=Vector3(0,PI-angle,.35*sin(angle*2.))
		bird.scale=Vector3.ONE*.19*clampf(minf(down-1.35,2.84-down)*6.,.001,1.)

func revive():
	rig.stand_up()
	hp=60
	down=0.
	if person:
		person.status="active"
		label.text=person.name
		label.modulate=Color("8cf7ba")
		label.visibility_range_end=28.

func pose(dt,camera,crouched=false,motion=null):
	cooldown=0. if cooldown<=dt+.00001 else cooldown-dt
	recoil=maxf(0.,recoil-dt)
	slow=maxf(0.,slow-dt)
	flinch=maxf(0.,flinch-dt*3.22)
	pose_dt+=dt
	if not hero:
		var d=position.distance_squared_to(camera.position)
		if person and hp>0:label.visible=d>22.0 and (armed or d<180.)
		if pose_dt<(.16 if d>1600 else (.055 if d>400 else .019)):return
		if not camera.is_position_in_frustum(position) and pose_dt<.4:return
	var firing=recoil>.001
	rig.update({"aim_point":aim,"velocity":velocity,"crouch":1. if crouched or tactics.phase=="duck" else 0.,"sprint":motion.sprinting if motion else fleeing or velocity.length_squared()>42,
		"air":1. if motion and motion.air else 0.,"land":motion.landing if motion else 0.,
		"slide":1. if gun and gun.sliding else 0.,
		"reload":1.-gun._reload_left/gun.weapon.reload if gun and gun.reloading() else -1.,
		"ready":1. if armed else 0.,"aiming":1. if firing or (gun and gun.aiming) else 0.,"recoil":recoil*5.,"flinch":flinch*.29,"flash":maxf(flinch,maxf(0.,recoil-.14)*16.)},minf(.15,pose_dt))
	pose_dt=0.

func face(to:Vector3):
	aim=to+Vector3.UP*1.25
	var v=to-position
	if Vector2(v.x,v.z).length_squared()>.01:rotation.y=atan2(-v.x,-v.z)
