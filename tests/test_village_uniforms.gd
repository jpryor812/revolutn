extends SceneTree
## Exercise the same actor factory, raid order and recovery path as a saved night.
const Village=preload("res://scripts/estate/village.gd")
const Uniform=preload("res://scripts/anim/army_uniform.gd")
const Tactics=preload("res://scripts/town/raid_tactics.gd")
var errors:=0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	if DisplayServer.get_name()=="headless": load("res://scripts/fx/sfx.gd").muted=true
	play.call_deferred()

func play():
	var m=load("res://scenes/standalone.tscn").instantiate()
	m.save_path="user://uniforms_test.json"
	root.add_child(m)
	current_scene=m
	for i in 8: await physics_frame
	m._enter_settlement(true)
	m.management.leave(true)
	var raid=m.town_world.raid
	m.estate.clock.day=20
	m.estate.t.day=20
	m.estate.state.night=20
	var order=[{"kind":"rifle"}]
	for role in Village.SPECIALS: order.append({"kind":role})
	order.append({"kind":"sniper"})
	raid.begin({"port":order.size()},false,false,{"port":order},"garrison",order.size()*2)
	var rows=raid.soldiers
	check(rows.size()==order.size(),"All uniform orders delivered")
	var coats=[]
	var weapons={}
	for row in rows:
		var role=row.kind
		var rig=row.who.rig
		var gun=rig.gun
		var target=row.who.global_position+Vector3(0,1.6,25)
		rig.update({"ready":1.,"aiming":1.,"aim_point":target},.1)
		rig.present(target)
		check(gun.is_ancestor_of(rig.muzzle) and rig.muzzle_position().is_finite() and gun.to_local(rig.muzzle_position()).z<-.2,role+" muzzle follows its grip")
		if role=="rifle":
			check(gun.name=="banana_rifle" and not rig.bareheaded,"Classic rifleman is unchanged")
			continue
		var dye=rig.fabric.get_instance_shader_parameter("coat_dye")
		var gear=gun.get_child(-1)
		check(gear is MeshInstance3D and gear.mesh is ArrayMesh and gear.mesh.get_surface_count()>0,role+" uses fitted gun geometry")
		if weapons.has(role):
			check(gear.mesh==weapons[role],"Reinforcements share the baked mesh")
		else:
			check(not coats.has(dye) and not weapons.values().has(gear.mesh),role+" has unique clothing and hardware")
			coats.append(dye)
			weapons[role]=gear.mesh
		if role not in Uniform.SHAKO:
			check(rig.bareheaded and rig.sk.get_node("UniformHead").bone_name=="Head",role+" headgear attached")
		if role=="saboteur":
			check(row.bomb.get_parent() is BoneAttachment3D,"Unlit charge moves with saboteur")
			Tactics.plant(row)
			check(row.bomb.get_parent()==row.who.visual,"Armed charge leaves the belt")
			Tactics.disarm(row)
			check(not row.has("bomb") and not rig.bareheaded and rig.rifle,"Spent saboteur resumes rifle kit")
		if role=="cart": check(row.who.visual.has_node("ArmouredCart"),"Armoured mantlet is part of the cart")
		if role=="officer": check(rig.sk.find_bone("Parrot")>=0,"Officer keeps his parrot")
	check(coats.size()==Village.SPECIALS.size(),"Every specialist has its own coat")
	var second=rows.filter(func(r):return r.kind=="second")[0].who
	second.take_damage(10000.)
	check(second.rig.gun==null and second.has_meta("rally"),"Two-lives soldier drops the gun on knockout")
	second._run_home()
	check(second.is_alive() and second.rig.gun.get_child(-1).mesh==weapons.second and not second.rig.bareheaded,"Revival restores the specialist's own weapon and hat")
	print("UNIFORM FAILURES ",errors)
	quit(int(errors>0))
