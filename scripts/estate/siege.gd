extends RefCounted
## Live batteries belong to a single home raid. Only magazine timers, health,
## aim points and shells are saved. Scene nodes are rebuilt on every restore.
const VL=preload("res://scripts/world/village_layout.gd")
const Art=preload("res://scripts/estate/siege_art.gd")
const Round=preload("res://scripts/estate/siege_round.gd")
const Sfx=preload("res://scripts/fx/sfx.gd")
const Fx=preload("res://scripts/fx/fx.gd")
const LAND=Vector2(-6,-62)
const SEA=Vector2(-18,178)
const CAPACITY={"gun":180.,"crew":55.,"turret":180.,"hull":600.}
const SALVOS=5
const RELOAD=14.
const LEAD=4.
var game
var stage:Node3D
var parts:Dictionary={}
var rounds:Array=[]
var data:Dictionary={}
var hull_origin:Vector3
var aim_clock:=0.
var lock:Vector3

# Deliberately outside the infantry roster. A gun isn't a capturable soldier,
# and a ship can't be pulled back into the village by the straggler routine.
class Target extends StaticBody3D:
	var kind:String
	var id:String
	var siege
	var max_health:float
	var health:float
	var aim:Vector3
	var rig
	var badge:Label3D
	var pivot:Node3D
	var muzzle:Node3D
	var recoil:=0.
	var flash:=0.

	func is_alive():
		return health>0 and is_in_group("siege_targets")

	func aim_point():
		return to_global(aim)

	func take_damage(amount:float,point:=Vector3.ZERO,_normal:=Vector3.ZERO,info:Dictionary={}):
		if amount<=0 or not is_alive(): return
		var by=info.get("source")
		if by is Node and is_instance_valid(by) and by.is_in_group("aliens"): return
		var hit=amount
		if kind!="crew":
			if info.get("ap",false): hit*=1.5
			elif info.get("kind","bullet") not in ["mortar","coastal"]:
				hit*=.55 if kind=="gun" else .05
		health=maxf(0.,health-hit)
		siege.data.hp[id]=health
		flash=.25
		if by==siege.game.m.survivor and info.get("kind")=="bullet":
			siege.game.m.hud.hitmarker("kill" if health<=0 else "hit")
		if health<=0:
			siege.knock_out(self,point)
		else:
			refresh()

	func refresh():
		if badge: badge.text="%s  %d/%d"%[{"gun":"Field gun","hull":"Battleship","port":"A","starboard":"B"}.get(id,"Crew"),ceili(health),max_health]

	func stand_down():
		collision_layer=0
		remove_from_group("siege_targets")
		if badge: badge.hide()

	func box(center,size):
		var c=CollisionShape3D.new()
		c.shape=BoxShape3D.new()
		c.shape.size=size
		add_child(c)
		c.position=center

func setup(g):
	game=g

func start(kind):
	finish()
	if kind not in ["artillery","naval"]: return
	var guns={"gun":7.} if kind=="artillery" else {"port":7.,"starboard":12.}
	var hp={"gun":CAPACITY.gun,"left":CAPACITY.crew,"right":CAPACITY.crew} if kind=="artillery" else {"hull":CAPACITY.hull,"port":CAPACITY.turret,"starboard":CAPACITY.turret}
	game.state.siege={"kind":kind,"hp":hp,"guns":guns,"time":0.,"shots":0,"flight":[]}
	_mount()

func _clear():
	# A shot fired at a departing battery must not land in tomorrow's raid.
	if data.get("counterfire",[]):
		for shell in game.m.get_tree().get_nodes_in_group("defense_shells"):
			if not shell.record: continue
			shell.set_physics_process(false)
			shell.queue_free()
	if is_instance_valid(stage):
		for target in parts.values(): target.stand_down()
		stage.hide()
		stage.queue_free()
	stage=null
	parts.clear()
	rounds.clear()
	data={}

func finish():
	if data and game.recorder: game.recorder.siege_end(data)
	_clear()
	game.state.erase("siege")

func restore():
	_clear()
	if not game.state.get("siege",{}) or not game.m.town_world.raid.active: return
	_mount()

func _mount():
	data=game.state.siege
	aim_clock=0.
	stage=Node3D.new()
	stage.name="GovernmentBattery"
	game.m.world.add_child(stage)
	if data.kind=="artillery": _battery()
	else: _dreadnought()
	for piece in parts.values():
		if piece.health<=0: _disable(piece)
		if piece.id in data.guns and not _firing(piece.id): piece.stand_down()
	_retire_if_done()
	preload("res://scripts/town/mortar.gd").restore(game.m,data)
	for f in data.flight:
		rounds.append(Round.new(stage,f,_radius()))
	_pose(0.)

func _piece(parent,id,kind,origin,center,size,label_height):
	var piece=Target.new()
	piece.name=id.capitalize()
	piece.id=id
	piece.kind=kind
	piece.siege=self
	piece.max_health=CAPACITY[kind]
	piece.health=data.hp[id]
	piece.aim=center
	piece.collision_layer=4
	piece.collision_mask=0
	piece.add_to_group("siege_targets")
	parent.add_child(piece)
	piece.position=origin
	piece.box(center,size)
	if label_height>0:
		piece.badge=Art.badge(piece,label_height)
		piece.refresh()
	parts[id]=piece
	return piece

func _battery():
	var deck=VL.at(LAND,game.m.world.terrain.ground_height)+Vector3.UP*.12
	Art.platform(stage,deck)
	var gun=_piece(stage,"gun","gun",deck,Vector3.UP*1.12,Vector3(2.3,2.1,2.75),3.9)
	Art.howitzer(gun)
	for side in [-1,1]:
		var point=deck+Vector3(1.78*side,0,-.6)
		var loader=_piece(stage,"left" if side<0 else "right","crew",point,Vector3.UP*1.1,Vector3(.82,2.2,.82),0.)
		Art.crew(loader,side)

func _dreadnought():
	hull_origin=VL.at(SEA)
	hull_origin.y=VL.RL.SEA
	var ship=_piece(stage,"hull","hull",hull_origin,Vector3.UP*1.9,Vector3(41,5,8.7),18.)
	ship.box(Vector3(0,6.,0),Vector3(17.,4.5,5.8))
	ship.box(Vector3(-24.,2.,0),Vector3(7.,4.4,5.3))
	ship.box(Vector3(24.,2.,0),Vector3(7.,4.4,4.5))
	Art.ship(ship)
	for side in [-1,1]:
		var turret=_piece(ship,"port" if side<0 else "starboard","turret",Vector3(side*15.,4.27,-.7),Vector3.UP*1.45,Vector3(5.7,3.2,5.35),7.)
		Art.naval_mount(turret)

func _spent(id):
	return data.guns[id]>=7.+SALVOS*RELOAD

func _firing(id):
	if _spent(id) or data.hp[id]<=0: return false
	if id=="gun": return data.hp.left>0 or data.hp.right>0
	return data.hp.hull>0

func pending():
	if not data: return false
	if data.flight: return true
	for id in data.guns:
		if _firing(id): return true
	return false

func targets():
	var result=[]
	if data:
		for node in parts.values():
			if node.is_alive(): result.append(node)
	return result

func summary():
	if not data: return ""
	var guns=0
	for id in data.guns:
		if _firing(id): guns+=1
	if not guns:
		if data.flight: return "Incoming shell"
		if data.kind=="naval": return "Battleship sunk" if data.hp.hull<=0 else "Broadside ended"
		return "Field gun silent"
	if data.kind=="naval": return "Offshore   •   %d %s   •   Hull %d%%"%[guns,"turrets" if guns>1 else "turret",ceili(100.*data.hp.hull/CAPACITY.hull)]
	return "North gun   •   %d crew"%[int(data.hp.left>0)+int(data.hp.right>0)]

func _disable(piece):
	piece.stand_down()
	if piece.rig:
		piece.rig.knock_out(Vector3.FORWARD)
	elif piece.kind!="hull":
		piece.pivot.rotation.x=-.33
		Art.smoke(piece,piece.aim,1.2)

func knock_out(piece,at):
	_disable(piece)
	if piece.kind=="hull":
		for id in data.guns: parts[id].stand_down()
		data.sunk=data.time
	elif piece.kind=="crew" and data.hp.left+data.hp.right==0:
		parts.gun.stand_down()
	if piece.kind=="crew":
		Sfx.play(stage,"alien_die",piece.global_position)
	else:
		Fx.burst(stage,"impact_metal",at if at!=Vector3.ZERO else piece.aim_point(),Vector3.UP)
		Sfx.play_ui(stage,"thud",-5.)
	_retire_if_done()
	game.m.hud.toast(summary())

func _retire_if_done():
	if data.guns.keys().any(_firing): return
	for p in parts.values(): p.stand_down()

func _radius():
	return 8. if data.kind=="naval" else 7.

func _target():
	# Alternate between the workforce, player and infrastructure. Lock the
	# point at launch so moving out of the warning circle always works.
	var n=int(data.shots)
	var buildings=game.damage.targets() if n%2==0 else []
	var people=[]
	if n%4==3:
		people=game.m.town_world.bodies.values().filter(func(p):return is_instance_valid(p) and p.is_in_group("humans") and p.visible)
	var at
	var label
	if n%2==0 and buildings:
		at=buildings[(n/2)%buildings.size()]
		label="building"
	elif n%4==3 and people:
		var p=people[(n/4)%people.size()]
		at=p.global_position
		label=p.person.name
	else:
		at=game.m.survivor.global_position
		label="your position"
	# Small deterministic dispersion. No per-frame random draws or rerolls
	# when reloading the game during the four seconds before impact.
	var a=Vector2.from_angle(2.4*n+float(game.clock.day))*1.2
	var point=at+Vector3(a.x,0,a.y)
	point.y=game.m.world.terrain.ground_height(point.x,point.z)
	return [point,label]

func _fire(id):
	var piece=parts[id]
	var selected=_target()
	var to:Vector3=selected[0]
	var dir=piece.global_position.direction_to(to)
	piece.rotation.y=atan2(-dir.x,-dir.z)
	piece.recoil=.6
	aim_clock=0.
	var origin=piece.muzzle.global_position
	var f={"start":[origin.x,origin.y,origin.z],"end":[to.x,to.y,to.z],"remaining":LEAD,"duration":LEAD}
	data.flight.append(f)
	rounds.append(Round.new(stage,f,_radius()))
	data.shots+=1
	data.guns[id]+=RELOAD
	if _spent(id):
		piece.stand_down()
		_retire_if_done()
	Fx.muzzle_flash(stage,origin,dir,Color("ffac44"))
	Sfx.play_ui(stage,"shot",-9.)
	Sfx.play_ui(stage,"thud",-6.)
	game.m.hud.toast(("Naval salvo" if data.kind=="naval" else "Field gun")+"   •   "+selected[1]+"   •   Clear the red circle!")

func _pose(dt):
	# Swing towards the next mark while loading, then take the last fix at
	# launch. The trajectory never follows the player after that.
	aim_clock-=dt
	if aim_clock<=0. and data.guns.keys().any(_firing):
		lock=_target()[0]
		aim_clock=.35
	if data.kind=="naval":
		var ship=parts.hull
		var sinking=clampf((data.time-data.get("sunk",data.time))/5.,0.,1.)
		ship.position=hull_origin+Vector3.UP*(.14*sin(data.time*1.4)-sinking*15.)
		ship.rotation.z=.009*sin(.93*data.time)-sinking*.19
		ship.rotation.x=.014*sin(1.7*data.time)+sinking*.52
		ship.visible=sinking<1.
	for piece in parts.values():
		if piece.pivot and piece.is_alive() and _firing(piece.id):
			var dir=piece.global_position.direction_to(lock)
			piece.rotation.y=lerp_angle(piece.rotation.y,atan2(-dir.x,-dir.z),minf(1.,dt*4.))
		if piece.rig:
			piece.rig.update({"crouch":.25+.18*sin(data.time*2.4),"flash":piece.flash},minf(dt,.1))
		if piece.pivot and piece.recoil>0:
			piece.recoil=maxf(0.,piece.recoil-dt)
			piece.pivot.position.z=piece.recoil
		if piece.badge and piece.badge.visible:
			piece.badge.modulate=Color.WHITE if piece.flash>0 else Color("ffcb84")
		piece.flash=maxf(0.,piece.flash-dt)

func tick(dt):
	if not data: return
	data.time+=dt
	_pose(dt)
	for i in range(data.flight.size()-1,-1,-1):
		var f=data.flight[i]
		f.remaining-=dt
		var round=rounds[i]
		round.update(dt)
		if f.remaining<=0:
			var at=round.landing
			round.clear()
			rounds.remove_at(i)
			data.flight.remove_at(i)
			var naval=data.kind=="naval"
			game.blast(at,_radius(),54. if naval else 48.,"Naval shell" if naval else "Artillery")
			if not data: return
	for id in data.guns:
		if _firing(id) and data.time>=data.guns[id]: _fire(id)
