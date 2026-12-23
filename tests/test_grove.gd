extends SceneTree
## Don Chencho's request: hiring the farmers on the spot, and the first two crates going straight into
## the ground. Then what Captain Hale buys.
var fails:=0
func check(ok:bool,what:String) -> void:
	print(("PASS " if ok else "FAIL ")+what)
	if not ok: fails+=1
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/grove_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	m.survivor.use_device_input=false
	m.story._accept()
	var t=m.town_world.town
	var q=m.campaign.quests
	var card=m.story.card
	t.buy_plot()
	t.money=20
	m.story.beats["raid_1"]=true
	m.day.first_due=-2.
	card.close()
	m.story.talk_person("chencho")
	check(card.is_open and "replant the first two crates" in String(card.spec.text),"Chencho says they'll replant the first two crates")
	check(card.choose("You're hired") and not card.is_open and q.FARMERS.all(q.farming) and t.money==17,"Hired on the spot for $3 ($%d left)"%t.money)
	for p in t.plants():
		p.growth=99999.
		t._restage(p)
	check(t.plants().all(func(p):return int(p.stage)==3),"Both trees are ripe")
	var stored:=0
	var most:=0
	for i in 6000:
		t.tick(.1,.02)
		stored=maxi(stored,t.count("store"))
		for p in t.people: if p.task.has("seedling"): most=maxi(most,1)
		if t.plants().size()>=4: break
	check(t.plants().size()==4 and stored==0 and most==1,"Both crates go from their arms into the ground, none to the storehouse (%d trees, %d stored)"%[t.plants().size(),stored])
	check(t.people.all(func(p):return p.carrying.is_empty()) and t.suckers==0 and t.crates_at("loose").is_empty(),"Nothing left over")
	for i in 60: await physics_frame
	check(q.done("chencho") and t.civic.shipping,"The grove is restored and Hale docks")
	for p in t.plants().filter(func(x):return x.old):
		p.growth=99999.
		t._restage(p)
	for i in 4000:
		t.tick(.1,.02)
		if t.count("store")+t.count("ship")>=2: break
	check(t.plants().size()==4 and t.count("store")+t.count("ship")>=2,"The next crates are kept for export")
	# Hale.
	t.money=100
	for id in ["wood","scrap_metal","stone","cloth"]: t.stock.add(id,10-t.stock.count(id))
	for id in ["necklace","gear","watch"]: t.civic[id]=1
	card.close()
	m.story.open_dock()
	for row in [["wood",2,1],["scrap_metal",1,1],["stone",1,2],["necklace",1,4],["gear",1,4]]:
		var had:int=t.stock.count(row[0]) if row[0] in ["wood","scrap_metal","stone"] else int(t.civic[row[0]])
		var cash:int=t.money
		check(m.story.sell_material(row[0]) and t.money==cash+row[2] and (t.stock.count(row[0]) if row[0] in ["wood","scrap_metal","stone"] else int(t.civic[row[0]]))==had-row[1],"Sell %d %s for $%d"%[row[1],row[0],row[2]])
	check(not m.story.sell_material("gear"),"Can't sell what you don't have")
	for id in ["wood","scrap_metal","stone","cloth"]: check(float(t.SALES[id][1])/t.SALES[id][0]<t.price(id),"No profit in buying %s to sell it back"%id)
	print("GROVE FAILURES ",fails)
	DirAccess.remove_absolute(m.save_path)
	quit(fails)
