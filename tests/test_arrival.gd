extends SceneTree
const VL=preload("res://scripts/world/village_layout.gd")
var errors:=0
func check(ok:bool,title:String) -> void:
	print("PASS " if ok else "FAIL ",title)
	if not ok: errors+=1

func _initialize() -> void:
	play.call_deferred()

func play() -> void:
	var main:Node=load("res://scenes/main.tscn").instantiate()
	main.save_path="/tmp/first_steps_%d.json"%OS.get_process_id()
	root.add_child(main)
	current_scene=main
	for i in 10: await physics_frame
	main._enter_settlement()
	var p:Node3D=main.survivor
	var world:Node=main.town_world
	var t:RefCounted=world.town
	var clock:Node=main.day.clock
	var g:Node=main.campaign
	var hints:Node
	for child in g.get_children():
		if child.has_method("label"): hints=child
	main.story._accept()
	check(is_equal_approx(main.day.first_due+main.day.FIRST_WALK,clock.minute+60.),"Soldiers arrive one hour after accepting")
	await create_timer(.4).timeout
	check(not t.civic.shipping and world.captain.visible and g.quests.room.visible and g.quests.has_water(),"Captain Hale is on the pier; the chapel and well are intact")
	main.story.open_dock()
	check(main.story.card.is_open and main.story.card.choose("Aye aye"),"...and she only says come back later")
	var ids:Array=t.present().map(func(x):return x.id)
	ids.sort()
	check(ids==["beto","chencho","lupe","tomas"],"Four villagers to hire before the raid (%s)"%[ids])
	p.global_position=VL.at(VL.ELDER)
	main.story.talk_elder()
	check(main.story.card.choose("Buy Canela") and main.company.s.horse and t.money==38 and not main.company.s.invited,"Buy donkey without starting Chapter 2")
	p.global_position=world._on_ground(VL.BOULDER+Vector2(0,1.6))
	p.orbit.rotation=Vector3.ZERO
	await physics_frame
	p._enter_cover()
	check(p.cover!=null,"Boulder cover")
	p._leave_cover()
	var cash_before:int=t.money
	for id in ["lupe","beto"]: t.hire(id,"guard")
	check(cash_before-t.money==t.wage(t.person("lupe"))+t.wage(t.person("beto")) and t.wage(t.person("lupe"))==2 and t.wages_due()==0,"Hiring pays a dollar per level up front ($%d)"%(cash_before-t.money))
	clock.advance(main.day.first_due-clock.minute+.1)
	var raid=world.raid
	var closest:=INF
	for i in 25:
		await create_timer(1.,true).timeout
		if paused: main.story.card.close()
		var z:=[]
		for s in raid.soldiers:
			if is_instance_valid(s.who):
				closest=minf(closest,p.global_position.distance_to(s.who.global_position))
				z.append(roundi(s.who.global_position.z))
		print("TRACE ",i," ",z," ",closest," ",raid.report.knocked_out," ",raid.report.ran," ",world.bodies.lupe.shots_fired+world.bodies.beto.shots_fired)
		if closest<24 or not raid.active: break
	check(raid.report.ran==0 and closest<25,"Reached player")
	quit(errors)
