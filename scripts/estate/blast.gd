extends RefCounted
## The fruit is cosmetic. Apply exactly one falloff hit per person or structure.
const Fire=preload("res://scripts/fx/fire_fx.gd")
const Sfx=preload("res://scripts/fx/sfx.gd")
const Fruit=preload("res://scripts/fx/banana_fx.gd")

class Spray extends MultiMeshInstance3D:
	var velocity:Array[Vector3]=[]
	var age:=0.
	func _process(dt):
		age+=dt
		if age>=1.5:
			queue_free()
			return
		for i in velocity.size():
			var at=velocity[i]*age-Vector3.UP*10.*age*age
			var spin=Basis(Vector3.UP,i*2.4)*Basis(Vector3.RIGHT,(age*14.+i)*(-1 if i%2 else 1))
			multimesh.set_instance_transform(i,Transform3D(spin.scaled(Vector3.ONE*2.8*(1.-smoothstep(.7,1.5,age))),at))

static func burst(world,at:Vector3,radius:float):
	if DisplayServer.get_name()=="headless": return
	Fire.boom(world,at,clampf(radius/5.,.75,1.7))
	Sfx.play(world,"rifle",at,3.,.05,190.)
	Sfx.play(world,"impact_wood",at,6.,.1,100.)
	var spray=Spray.new()
	spray.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.multimesh=MultiMesh.new()
	spray.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	spray.multimesh.mesh=Fruit.banana()
	spray.multimesh.instance_count=26
	for i in spray.multimesh.instance_count:
		var dir=Vector3.FORWARD.rotated(Vector3.UP,i*2.4)
		spray.velocity.append(dir*radius*(.5+.15*(i%6))+Vector3.UP*(5.+i%8))
	world.add_child(spray)
	spray.global_position=at+Vector3.UP*.35
	spray._process(0.)

static func impact(game,at:Vector3,radius:float,power:float,source:String):
	if radius<=0 or power<=0: return
	var world=game.m.town_world
	var p=game.m.survivor
	var state=game.state
	if not state.has("barrage"): state.barrage={"hits":0,"wounded":[],"trees":0}
	state.barrage.hits+=1
	burst(world,at,radius)
	game.damage.hit(at,radius,power)
	var info={"kind":"explosion","head":false,"weapon":source}
	# Measure to the nearest point along the upright body, so explosions
	# on the ground and on a rooftop have different effective radii.
	for who in [p]+world.bodies.values():
		if not is_instance_valid(who) or not who.is_alive(): continue
		if who!=p and (who.person.has("away") or who.person.bonked>0): continue
		var pos:Vector3=who.global_position
		pos.y=clampf(at.y,pos.y,pos.y+1.6)
		var d=pos.distance_to(at)
		if d>=radius: continue
		who.take_damage(power*(1.-d/radius),at,Vector3.UP,info.duplicate())
		if who!=p and who.person.id not in state.barrage.wounded:
			state.barrage.wounded.append(who.person.id)
