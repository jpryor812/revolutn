extends SceneTree
## The second December list: the first two contracts, Hale's prices, the road and the hill, orders,
## timers, waking people, shortages, coop and cow, paid news, village defenses and live pitches.
const VL=preload("res://scripts/world/village_layout.gd")
const Pass=preload("res://scripts/world/ranch_pass.gd")
const Catalog=preload("res://scripts/build/piece_catalog.gd")
var fails:=0
var m:Node

func check(ok:bool,what:String) -> void:
	print(("PASS " if ok else "FAIL ")+what)
	if not ok: fails+=1

func _initialize() -> void: run.call_deferred()

func run() -> void:
	m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/orders_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	m.survivor.use_device_input=false
	m.story._accept()
	var t=m.town_world.town
	var tr=t.trade
	var inv=t.stock
	t.buy_plot()
	t.civic.shipping=true
	for p in t.people: if p.id in ["chencho","tomas","lupe","beto","nico","nena"]: p.arrives=1

	# Contracts.
	m.day.clock.day=1
	m.day.clock.minute=900.
	t.day=1
	t.minute=900.
	tr._sailed_day=1
	for i in 4: t._new_crate("store",VL.STOREHOUSE)
	m.campaign.c.briefed=true
	m.campaign.sign_lesson()
	var first:Dictionary=tr.open_contracts()[0]
	check(int(first.crates)==4 and int(first.ship_by)==2,"First contract: %d crates on Day %d's ship"%[first.crates,first.ship_by])
	var second:Array=tr.offers.filter(func(o):return o.get("starter",false))
	check(second.size()==1 and int(second[0].crates)==6 and int(second[0].ship_by)==3,"Then six for the ship after")
	t.hire("chencho","farmer")
	t.hire("tomas","farmer")
	t.hire("lupe","guard")
	t.hire("beto","guard")
	check("explor" in m.campaign.lesson().to_lower() and not "needs" in m.campaign.lesson(),"Signed, so go exploring: "+m.campaign.lesson())
	var plan:Dictionary=tr.capacity_plan()
	var row:Dictionary={}
	row=plan[first.id]
	var words:String=tr.terms(first,row)
	check(row.get("reason","-")=="" and "Ships Day 2" in words and "Paid Day 3" in words,"Words match the plan: "+words)
	var late:Dictionary=first.duplicate(true)
	late.ship_by=3
	check("Ships Day 2" in tr.terms(late,row) and "Paid Day 3" in tr.terms(late,row) and "Day 3" in tr.terms(late,row).get_slice("Deadline",1),"A later deadline is called a deadline: "+tr.terms(late,row))

	# Hale.
	t.money=200
	check([t.price("stone")*4,t.price("wood")*4,t.price("scrap_metal")*4]==[12,4,8],"Four stone $12, four wood $4, four metal $8")
	var stone:int=inv.count("stone")
	m.story.open_dock()
	check(m.story.card.choose("Stone: Buy 4") and inv.count("stone")==stone+4 and t.money==188,"Stone comes in fours")
	check(m.story.card.choose("Stone: Sell 1   $2") and t.money==190,"One stone sells for $2")
	check(m.story.card.choose("Stone: Sell 1") and t.money==192 and inv.count("stone")==stone+2,"and so does the next")
	var planted:int=t.plants().size()
	var grown:int=t.crates_grown()
	check(m.story.card.choose("Buy a banana crate"),"Hale sells a banana crate")
	check(t.money==177 and m.town_world.carried>0 and t.suckers==0 and t.plants().size()==planted and t.crates_grown()==grown,"$15, in your hands, not planted, not counted as grown")
	var id:int=m.town_world.carried
	tr.loading=0
	check(t.put_crate(id,VL.DOCK)=="loose","Set down on the dock it isn't sold back for $2")
	t.take_crate(id)
	check(t.plant_carried(t.next_free_plot(),id) and t.plants().size()==planted+1,"And you can plant it yourself")
	m.town_world.carried=0

	# What the coop and the cow cost.
	var coop:Dictionary=Catalog.get_def("coop")
	var cow:Dictionary=Catalog.get_def("dairy")
	check(coop.cost=={"wood":4} and coop.price==30 and cow.cost=={"wood":6} and cow.price==40,"Coop 4 wood and $30, cow 6 wood and $40")

	# Orders and clocks.
	m.day.first_due=-2.
	m.story.beats["raid_1"]=true
	t.civic.first_defense=true
	t.civic.intel=0
	var g:Node=m.campaign.community
	check(not g.timers().any(func(r):return "Troops" in r.title),"No clock until you've read their orders")
	m.campaign.read_orders(1)
	check(m.story.card.is_open and m.story.card.spec.screen.lines.size()>=4,"The orders are a letter")
	var press:=InputEventKey.new()
	press.physical_keycode=KEY_ENTER
	press.pressed=true
	m.story.card.spec.screen._opened=-1000
	m.story.card.spec.keys.call(press)
	check(not m.story.card.is_open and not paused,"Enter puts it away")
	var due:Array=g.timers().filter(func(r):return "Troops" in r.title)
	check(due.size()==1 and due[0].left>0,"And the clock starts: %s %s"%[due[0].title,g.clocks.span(due[0].left)] if due.size() else "And the clock starts")

	# Falling short while still in the lessons.
	m.campaign.c.briefed=false
	for id2 in ["chencho"]: t.civic[id2+"_done"]=true
	m.campaign.c.erase("leave_by")
	if m.campaign.quests.current()!="chencho":
		g.check_needs()
		check(t.civic.has("leave_by") and g.timers().any(func(r):return "leaves" in r.title),"Short of %s: a clock for that too"%", ".join(g.shortages()))
	else:
		check(not g.watching(),"Nobody complains before the grove is replanted")
		m.campaign.c.briefed=true
		g.check_needs()
		check(t.civic.has("leave_by") and g.timers().any(func(r):return "leaves" in r.title and "ood" in r.why),"Short: a clock for that too")
	check(g.needs_card().items.size()>2,"The card says what's missing")
	m.campaign.c.briefed=true

	# Down for the first time.
	t.civic.erase("revived")
	t.person("lupe").state="bonked"
	t.person("lupe").bonked=99.
	m.story._on_happened("bonked",{"id":"lupe"})
	check(t.civic.get("revive_told",false) and m.story.someone_down().get("id","")=="lupe","First one down: you're told, and pointed there")
	check("hold E" in str(m.story.revive_card("lupe").items),"The card says how")
	m.objectives._update()
	check("Lupe" in m.objectives.text(),m.objectives.text())
	m.survivor.ammo.bananas=20
	m.interactions.revive(t.person("lupe"))
	check(t.civic.get("revived",false) and m.story.someone_down().is_empty(),"Once you've woken someone it stops")

	# Paid.
	tr.news.emit("paid",{"city":"Havana","buyer":"Gulf & Caribbean Fruit Co.","paid":24,"crates":4})
	check(m.story.wire.visible and "PAID" in m.story.wire.headline.text and "$24" in m.story.wire.headline.text,"The telegraph says so: "+m.story.wire.headline.text)
	m.hud.set_purse(100,"")
	m.hud.set_purse(124,"")
	check(m.hud.gain.visible and m.hud.gain.text=="+$24" and m.hud.gain_text()=="+$24","+$24 flashes beside the cash")
	m.story.wire._process(9.)

	# The road and the hill.
	var raid=m.town_world.raid
	m.day.clock.minute=700.
	raid.begin({"port":8},false,false,{},"second")
	var road:Array=raid.soldiers.filter(func(s):return s.who.has_meta("road"))
	check(road.size()==6 and raid.soldiers.size()==8,"%d of %d take the road"%[road.size(),raid.soldiers.size()])
	for a in m.survivor.get_tree().get_nodes_in_group("humans"):
		if a.has_method("set_physics_process") and a!=m.survivor: pass
	m.survivor.health.max_health=1e9
	m.survivor.health.health=1e9
	m.survivor.global_position=VL.at(Vector2(60,60))+Vector3.UP
	var on:=0
	var seen:=0
	var bend:=0.
	var through:={}
	Engine.time_scale=3.
	for i in 2400:
		await physics_frame
		if i%10: continue
		for s in raid.soldiers:
			if not is_instance_valid(s.who) or not s.who.is_alive() or not s.who.has_meta("road"): continue
			var z:float=s.who.global_position.z
			if z>=Pass.TURN: through[s.who]=true
			elif s.phase!="home" and s.who.state!="engage" and not through.has(s.who):
				seen+=1
				var x:float=s.who.global_position.x
				if absf(x-Pass.x_at(z))<5.: on+=1
				bend=maxf(bend,x)
		if through.size()>=road.size(): break
	Engine.time_scale=1.
	check(seen>0 and float(on)/maxf(1.,seen)>.85 and bend>9.,"They follow its bends (%d of %d looks, out to x %.0f)"%[on,seen,bend])
	check(through.size()>=road.size()-1,"%d of %d came out at the village end"%[through.size(),road.size()])
	raid.retreat()
	for s in raid.soldiers: if is_instance_valid(s.who): m.director.despawn(s.who)
	raid._finish()
	t.set_alarm(false)

	# Defending a village.
	var co=m.company
	var league=co.competition
	co.s.invited=true
	if not league.active: league.launch()
	for i in 5: await physics_frame
	check(league.active,"Rivals are about")
	var v:Dictionary=league.s.villages[0]
	v.seen[0]=true
	if v.found<0: v.found=league.now()
	m.survivor.global_position=co.scene.point(league.place(3)+Vector2(1,4))+Vector3.UP*.3
	v.tasks=[]
	var job:Dictionary=m.build_mode._nearby_job()
	check(job.get("defs",[]).size()==4,"B near their flag offers four kinds of defense, before any troops")
	inv.refund({"wood":80,"stone":40,"scrap_metal":40})
	m.build_mode.job={}
	m.build_mode.start_job(job)
	var wood:int=inv.count("wood")
	var names:Array=m.build_mode.pieces.map(func(d):return d.id)
	var spot:Vector2=league.place(3)
	for piece in ["barricade","guard_tower","hand_peel","hand_peel","hand_peel"]:
		m.build_mode.select(names.find(piece))
		spot+=Vector2(3,0)
		m.build_mode.target={"slot":"job","key":null,"transform":Transform3D(Basis.IDENTITY,co.scene.point(spot)),"reason":""}
		m.build_mode.place()
	check(m.build_mode.enabled and v.works.size()==4 and inv.count("wood")<wood,"They go up, two turrets at most (%d up)"%v.works.size())
	check(league._turrets.size()==2 and league._works.size()>=4,"And they stand there")
	m.build_mode.target={"slot":"job","work":v.works[0],"reason":"x","transform":Transform3D.IDENTITY}
	m.build_mode.scrap()
	check(v.works.size()==3,"R takes one down again")
	m.build_mode.set_enabled(false)
	var troop:Array=m.director.spawn_squad("assault",1,co.scene.point(league.place(3)+Vector2(6,-14)),co.scene.point(league.place(3)),1.)
	league._fights[0]=troop
	v.paid=true
	v.defense_at=0.
	v.fight_started=league.now()
	var full:float=troop[0].health.health
	for i in 600:
		await physics_frame
		if not is_instance_valid(troop[0]) or troop[0].health.health<full: break
	check(not is_instance_valid(troop[0]) or troop[0].health.health<full,"The villagers' turrets shoot")
	for a in troop: if is_instance_valid(a): m.director.despawn(a)
	league._fights.erase(0)

	# Pitches keep up.
	var h:Dictionary=league.s.heroes[0]
	if h.found<0: league.discover(h,0)
	h.found=league.now()
	h.owner=-1
	var R=preload("res://scripts/town/recruiting.gd")
	var k:int=R.TOPICS.find_custom(func(x):return x.id=="people")
	h.likes[k]=5
	h.pitches[0]=[]
	league.pitch(h,k)
	var before:float=league.pitch_total(h,0)
	var count:int=league.amount(k)
	v.owner=0
	league.partner(v)
	var quiet:=[]
	for i in v.picks.size(): if not v.picks[i].star: quiet.append(i)
	for i in mini(3,quiet.size()): league.pick(v,quiet[i])
	check(league.amount(k)==count,"Choosing alone moves nobody")
	league.welcome(v)
	check(league.amount(k)==count+3,"Three chosen, three more people at once (%d, was %d)"%[league.amount(k),count])
	check(not v.has("picks"),"All places filled, so that's settled")
	for i in 12: m.town_world.spawn_worker(t.add_resident("Extra %d"%i,VL.PLAZA))
	var after:float=league.pitch_total(h,0)
	check(after>before,"This morning's pitch went up with them: %.1f, was %.1f"%[after,before])

	print("ORDERS FAILURES ",fails)
	DirAccess.remove_absolute(m.save_path)
	quit(fails)
