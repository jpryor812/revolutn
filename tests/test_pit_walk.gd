extends "res://tests/test_missing_shift.gd"
## Exercise real player collision across both branch doors and the remote
## puzzle controls. Patrols are isolated in test_missing_shift.
func walk(lower,side,depth):
	var target=mine.Depths.at(lower,Vector2(side,depth))
	for tick in 430:
		var pos=mine.local()
		var diff=Vector2(target.x-pos.x,target.z-pos.z)
		if diff.length()<.3 and abs(pos.y-target.y)<.3:
			p.intent.move=Vector2.ZERO
			return true
		p.intent.move=diff.normalized()
		await physics_frame
	print("FAIL blocked ",mine.local()," aiming at ",target)
	p.intent.move=Vector2.ZERO
	return false

func run():
	seed(323)
	m=load("res://scenes/main.tscn").instantiate()
	m.save_path="user://pit_walk.json"
	root.add_child(m)
	current_scene=m
	for i in 10:await physics_frame
	m._enter_settlement()
	m.story._accept()
	m.story.card.close()
	m.day.first_due=-2
	m.company.home.civic.crew=[0,1]
	m.company.home.civic.bay="race"
	m.company.s.invited=true
	g=m.company.competition
	g.launch()
	p=m.survivor
	mine=g.mine
	p.global_position=m.company.scene.point(g.place(7))
	g.interact(7)
	mine.accept()
	mine.q.down=255
	p.global_position=m.company.scene.point(mine.portal())
	mine.enter()
	p.use_device_input=false
	for lower in [false,true]:
		var route=[[0,5],[0,8],[-8,8],[-8,14],[-9.5,14],[-9.5,33],[0,33]]
		if lower:
			mine.q.sluice=5
			route=[[0,5],[-13,5],[-13,27],[-11,27],[-11,40],[0,40],[0,44.8]]
		p.global_position=mine.stage.position+mine.Depths.at(lower,Vector2(0,-4))+Vector3.UP*.1
		for i in 12:await physics_frame
		var back=route.duplicate()
		back.reverse()
		var ok=true
		for goal in route+back+[[0,-3]]:
			if not await walk(lower,goal[0],goal[1]):
				ok=false
				break
		check(ok,"Return on foot through "+("bell hall" if lower else "cistern"))
	quit(int(errors>0))
