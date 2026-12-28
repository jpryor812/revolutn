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
var down=0.
var recoil=0.
var slow=0.
var tower=false
var aim=Vector3.ZERO
var velocity=Vector3.ZERO
var pose_dt=0.
var slot=0
var column_lane=0.
var gun
var route=PackedVector2Array()
var blocked=false

func outfit(who,index=0,p={}):
	slot=index
	person=p
	enemy=who=="soldier"
	hero=who=="player"
	armed=who!="villager"
	var body
	if hero:body=Art.person("cast/player","")
	elif who=="matriarch":body=Art.person("elder","")
	elif enemy:body=Art.person("cast/soldier_"+"abc"[index%3],"")
	else:body=Art.person("villager_"+"abcd"[index%4],"")
	add_child(body)
	body.rotation.y=PI
	body.scale=Vector3.ONE*1.05
	rig=Rig.new()
	add_child(rig)
	rig.setup(body,enemy)
	rig.idles=not armed
	if hero:rig.set_gun("38_revolver")
	elif armed and not enemy:rig.set_gun("hunting_rifle")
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
	hp=2 if enemy else 100
	aim=position+Vector3(0,1.5,-30)

func is_alive():return hp>0

func knock():
	if not rig.is_down(): rig.knock_out(global_basis.z)
	if person:
		person.status="down"
		label.show()
		label.text="E   •   "+person.name
		label.modulate=Color("ffbf50")
		label.visibility_range_end=120.
	elif label: label.hide()
	velocity=Vector3.ZERO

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
	cooldown=maxf(0.,cooldown-dt)
	recoil=maxf(0.,recoil-dt)
	slow=maxf(0.,slow-dt)
	pose_dt+=dt
	if not hero:
		var d=position.distance_squared_to(camera.position)
		if person and hp>0:label.visible=d>22.0 and (armed or d<180.)
		if pose_dt<(.16 if d>1600 else (.055 if d>400 else .019)):return
		if not camera.is_position_in_frustum(position) and pose_dt<.4:return
	var firing=recoil>.001
	rig.update({"aim_point":aim,"velocity":velocity,"crouch":1. if crouched else 0.,"sprint":motion.sprinting if motion else velocity.length_squared()>42,
		"air":1. if motion and motion.air else 0.,"land":motion.landing if motion else 0.,
		"slide":1. if gun and gun.sliding else 0.,
		"reload":1.-gun._reload_left/gun.weapon.reload if gun and gun.reloading() else -1.,
		"ready":1. if armed else 0.,"aiming":1. if firing or (gun and gun.aiming) else 0.,"recoil":recoil*5.,"flash":maxf(0.,recoil-.14)*16.},minf(.15,pose_dt))
	pose_dt=0.

func face(to:Vector3):
	aim=to+Vector3.UP*1.25
	var v=to-position
	if Vector2(v.x,v.z).length_squared()>.01:rotation.y=atan2(-v.x,-v.z)
