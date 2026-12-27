extends SceneTree

var errors:=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize(): run.call_deferred()
func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/field_reports_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for j in 10: await physics_frame
	m._enter_settlement()
	m.story._accept()
	var g=m.campaign
	var t=g.town
	var co=m.company
	var league=co.competition
	var hero=m.survivor
	var cm=g.community
	var card=m.story.card
	var ex=m.expedition
	co.s.invited=true
	t.civic.shipping=true
	league.launch()
	cm.watch_goals(league)
	league.s.kos+=5
	cm.watch_goals(league)
	check("5 / 100" in cm.progress_queue.get("Soldiers defeated",""),"Five knockouts advance the first military goal")
	var v=league.s.villages[0]
	v.entry="military"
	league.find_village(v,0)
	league.rematch(v,1)
	check(v.defense_at-league.now()==1440,"Rival failure opens a full day to check in")
	league.check_in(v)
	check(not v.get("checked_in",false),"No remote reservation")
	hero.global_position=co.scene.point(league.place(3))
	league.ui.show("Council",0)
	check(card.choose("Ready to defend") and v.get("checked_in",false),"Check in through the council")
	card.close()
	v.defense_at=league.now()
	league._village_fights()
	check(v.claim==0 and league.defending(0).size()>0,"Checked-in party has priority")
	for a in league.defending(0):co.world.raid.director.despawn(a)
	league._fights.erase(0)
	league.rematch(v,0)
	v.defense_at=league.now()
	league._village_fights()
	check(v.claim==-1 and v.seen.all(func(found):return found),"Missed check-in opens defense to everyone")
	for a in league.defending(0): a.take_damage(10000.)
	check(v.claim==0,"First knockout claims defense")
	league._village_fights()
	check(v.owner==0,"Victory required to partner")
	cm.watch_goals(league)
	check(cm.progress_queue.has("Partner villages"),"Partner progress queued")
	league.Councils.initialize(league,v)
	var b=ex.camps[1]
	b.loot="civilian"
	b.searched=false
	b.clear=true
	ex.search(1)
	var who=b.candidate.duplicate()
	check("level" in card.spec.text and not b.searched,"See stats before deciding")
	card.close()
	ex.search(1)
	check(who==b.candidate,"Same stats after leaving the tent")
	check(card.choose("Send to "+v.name) and b.searched and t.civic.estates[v.site].refugees.size()==1,"Civilian settles with chosen partner once")
	g.drop(Vector2.ZERO)
	m.story._on_knocked_out()
	check(t.civic.drops.is_empty(),"No soldier loot after knockout")
	var q={"key":"beds","at":[hero.position.x,hero.position.z]}
	var house=league.build_job(0,q)
	check(house.def.id=="cottage" and house.left==1 and house.def.cost.cloth>=6,"House and three beds charged as one furnished build")
	var tree=g.skill_tree(Callable())
	root.add_child(tree)
	t.civic.xp_total=1350
	var points=cm.points()
	for i in [5,6,7,8,25,26,27,36]: tree.toggle(i)
	check(tree.pending.size()==8 and cm.points()==points,"Plan through both branches to a hybrid")
	tree.toggle(7)
	check(not tree.pending.has(8) and not tree.pending.has(36),"Remove dependent selections")
	tree.confirm()
	check(cm.points()==points-5 and t.learned(27),"Confirm only valid pending skills")
	tree.queue_free()
	var day=m.day
	day.first_due=-2
	day.clock.day=2
	day.clock.minute=1439.
	day.release_prologue()
	t.civic.crew=[0,1]
	t.civic.bay="race"
	check(day.troops_due().left==1381,"Late first export gives a full warning before the next 11 pm raid")
	day.second_done=true
	day.clock.day=4
	day.last_garrison=4
	day.last_rush=0
	var raid=m.town_world.raid
	raid.begin({"port":1},false,false,{},"garrison")
	raid.soldiers[0].who.take_damage(10000.)
	check(t.civic.drops.any(func(bag):return bag.get("next_attack",0)==7 and bag.attack_time==1380),"Loot orders name the next scheduled attack")
	print("SUMMARY ",errors," errors")
	quit(errors)
