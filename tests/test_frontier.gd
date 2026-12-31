extends SceneTree
const VL=preload("res://scripts/world/village_layout.gd")
var fails=0
func check(ok,title):
	print("PASS " if ok else "FAIL ",title)
	if not ok: fails+=1
func _initialize(): run.call_deferred()
func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/rhythm_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	var c=m.day.clock
	var t=m.town_world.town
	for frame in 3: await physics_frame
	var d=m.day
	var ex=m.expedition
	var raid=m.town_world.raid
	d.first_due=-2
	d.second_done=true
	d.last_garrison=5
	d.river_seed=0
	t.civic.bay="race"
	t.civic.crew=[0,1]
	t.set_facilities({"warehouse":1})
	for week in 12:
		var dates=d.river_times(week)
		check(dates.size() in [1,2] and dates.all(func(stamp):return not m.company.front.General.garrison_day(1+int(stamp/1440))),"One or two quiet-night incidents")
	var small=d.skirmish_size()
	var when=d.river_time(0)-31
	c.day=1+when/1440
	c.minute=when%1440
	t.day=c.day
	t.minute=c.minute
	m.survivor.global_position=VL.at(VL.PLAZA)
	m.town_world._last_minute=t.minute
	m.story.sleep_now(4)
	check(d.imminent() and m.survivor.exhausted,"Bugle interrupts sleep")
	var memo=d.save_state()
	d.load_state(memo)
	c.advance(29.)
	check(d.imminent() and not raid.active,"Warning survives reload")
	c.advance(1)
	check(raid.river and raid.sent==small,"Small raid dispatch")
	raid.load_state({})
	d.last_garrison=7
	d.last_rush=1
	c.day=10
	t.day=10
	c.minute=1380.
	d._dispatch()
	check(raid.garrison and raid.standing()==56,"Third garrison")
	check(d.dock_wave(7) and not d.dock_wave(10) and not raid.river,"Road and dock alternate")

	for n in 3:
		var living=raid.soldiers.filter(func(x):return x.who.is_alive())
		check(living.size()==[19,19,18][n],"Wave "+str(n+1))
		for s in living: s.who.take_damage(9999)
		raid._think=0
		raid._physics_process(.5)
	check(not raid.active,"Garrison defeated")
	raid.begin({"port":24},false,false,{},"dock_garrison")
	check(raid.river and raid.garrison and raid.standing()==24 and raid.soldiers.all(func(s):return s.who.global_position.distance_to(VL.at(VL.DOCK))<18.),"A full garrison can land at the dock")
	raid.load_state({})
	var g=m.company.competition
	m.company.s.invited=true
	g.launch()
	var v=g.s.villages.front()
	g.find_village(v,0)
	m.survivor.global_position=m.company.scene.point(g.place(3))
	for id in ["wood","stone","scrap_metal","cloth"]: t.stock.add(id,100)
	for i in 12: t._new_crate("store",VL.STOREHOUSE)
	v.tasks=[]
	for key in g.REQUESTS:
		var q={"key":key,"done":false}
		v.tasks.append(q)
		if key in ["rescue","bandits","statue","camp"]:
			q.camp=ex.target("Bandits" if key=="bandits" else "Army")
			for n in ex.camps[q.camp].left: ex.down(null,q.camp)
		g.field_tasks()
		if key in ["jaguar","fiesta"]:
			for j in 3: g.shot({"collider":g.props["0:"+key]})
		if key in ["medicine","mule"]: g.found(q)
		if g.BUILDS.has(key):
			var work=g.build_job(0,q)
			for j in work.left: work.done.call(Transform3D(Basis.IDENTITY,work.at+Vector3.RIGHT*2*j))
		else: g.finish_task(v,q,false)
		check(q.done,"Request "+key)
	g.draw_works()
	check(not g._turrets.is_empty(),"Village defense creates a usable turret")
	if g._turrets:
		var mount=g._turrets[0].node
		m.survivor.global_position=mount.global_position+Vector3.RIGHT
		var controls=m.campaign.turrets
		m.survivor.add_ammo("bananas",12)
		var spare=m.survivor.ammo.bananas
		controls.man(mount)
		check(controls.gun==mount and m.survivor.mounted,"Man a village gun")
		check(controls.load_six() and mount.rounds==36 and mount.get_meta("work").rounds==36 and m.survivor.ammo.bananas==spare-6,"R loads exactly six personal bananas into the saved village gun")
		controls.leave()
	for i in 3:
		if ex.camps[i].clear: continue
		for j in ex.camps[i].left: ex.down(null,i)
	var old=ex.camps.size()
	ex.morning(11)
	check(ex.camps.size()==old+1 and not m.get_viewport().get_camera_3d().is_position_in_frustum(ex.bases[old].position),"New camp off camera")
	quit(fails)
