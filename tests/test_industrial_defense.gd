extends SceneTree
const Catalog=preload("res://scripts/build/piece_catalog.gd")
const Piece=preload("res://scripts/build/buildable.gd")
const Mortar=preload("res://scripts/town/mortar.gd")
const Turrets=preload("res://scripts/town/peel_turrets.gd")
class Target extends Node3D:
	var damage:=0.
	func aim_point(): return global_position
	func is_alive(): return true
	func take_damage(n,at,norm,info): damage+=n
var fails:=0
func check(ok:bool,label:String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: fails+=1
func _initialize(): run.call_deferred()
func run():
	var world=Node3D.new()
	root.add_child(world)
	current_scene=world
	var weapons=[]
	for id in ["hand_peel","auto_peel","mortar"]:
		var piece=Piece.new()
		world.add_child(piece)
		piece.setup(Catalog.get_def(id))
		weapons.append(piece)
	check(weapons.map(func(p):return p.def.price)==[120,300,400],"Build prices")
	check(weapons.map(func(p):return Turrets.reach(p))==[45.,35.,80.],"Weapon ranges")
	var targets=[]
	for d in [25.,26.,29.,35.]:
		var foe=Target.new()
		world.add_child(foe)
		foe.add_to_group("aliens")
		foe.position=Vector3.RIGHT*d
		targets.append(foe)
	var mortar=weapons[2]
	mortar.rounds=10
	check(not Mortar.launch(mortar,Vector3.RIGHT*10,mortar,true,20.) and not Mortar.launch(mortar,Vector3.RIGHT*81,mortar,true,20.) and mortar.rounds==10,"Safe and maximum range")
	var preview=Mortar.preview(world,null,mortar.head.global_position,targets[0].position)
	check(preview.mesh.get_surface_count()==2,"Aim arc and splash ring")
	check(Mortar.launch(mortar,targets[0].position,mortar,true,20.) and mortar.rounds==5,"Five bananas per shot")
	check(targets[0].damage==0,"Projectile time of flight")
	for i in 80: await physics_frame
	check(targets[0].damage>targets[1].damage and targets[2].damage>0 and targets[3].damage==0,"Splash damage, distance falloff and safe target")
	quit(fails)
