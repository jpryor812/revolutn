extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Production=preload("res://scripts/overhead/production.gd")
var failures=0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func _initialize(): run.call_deferred()

func order(t,city,amount,deadline):
	var tr=t.trade
	var o=tr._offer_from(tr.port(city),"Hotel",amount,8,0.)
	tr.set_ship_by(o,deadline)
	o.merge({"state":"open","landed":0,"late":0,"paid":0,"source":"port","bonus":0},true)
	tr.contracts=[o]
	tr.loading=o.id
	return o

func recurring(short):
	var t=Town.new()
	t.money=1000
	t.minute=1300
	var o=order(t,"miami",40,5)
	o.daily=8
	o.first_day=1
	for d in range(1,7):
		t.day=d
		t.minute=0
		if d<=5:
			for i in (7 if short and d==2 else 8): t._new_crate("ship",Vector2.ZERO)
		t.trade.tick()
		if short and d==2:
			check(o.state=="failed","Missing a daily quota ends the deal")
			return
		if d<6: check(o.paid==0 and o.state=="open","Installment %d remains open"%d)
	check(o.paid>0 and o.landed==40,"The final delivery pays once")

func age_limits():
	var t=Town.new()
	t.minute=1380
	var tr=t.trade
	var c=t._new_crate("ship",Vector2.ZERO)
	c.born=tr.now()-47*60.
	var report=[]
	tr.capacity_plan({},tr.fleet(),report,3)
	check(report[0][0]==0 and report[0][4]==1 and report[1][5]==1 and report[2][4]==0,"48h cutoff and 72h spoilage counted once")
	check(not tr.would_land(c,tr.port("havana")),"No export at cutoff")
	c.strain="Cavendish"
	report.clear()
	tr.capacity_plan({},tr.fleet(),report,3)
	check(report[0][0]==1 and report[1][4]==1,"Variety extends eligibility")
	c.strain=""
	tr.owned.wax=true
	check(tr.would_land(c,tr.port("havana")),"Wax extends eligibility")
	tr.owned.clear()
	t._move(c,"store")
	t.set_facilities({"warehouse":true,"vents":true,"icehouse":true})
	report.clear()
	tr.capacity_plan({},tr.fleet(),report,4)
	check(report[0][4]==0 and report[1][4]==1 and report[3][5]==1,"Cooling applies only after installation")
	t.minute+=60
	check(tr.stage(c)==1,"Still ripe after one hour cooled")
	t._move(c,"ship")
	t.minute+=30
	check(tr.stage(c)==2,"Normal aging resumes on the pier")
	t._move(c,"spoiled")
	t._new_crate("ship",Vector2.ZERO)
	order(t,"havana",1,2)
	report.clear()
	tr.capacity_plan({},tr.fleet(),report,5)
	check(report[0][1]==1 and report.all(func(row):return row[4]==0 and row[5]==0),"Shipped stock never expires in later forecasts")

func run():
	age_limits()
	var broke=Town.new()
	broke.money=1
	broke.trade.fleet_bill(4,"Maintenance")
	check(broke.money==0 and broke.civic.fleet_due==3,"Unpaid operating expenses carry forward")
	broke.money=10
	broke.trade.fleet_bill(4,"Maintenance")
	check(broke.money==3 and broke.civic.fleet_due==0,"Arrears collected exactly once")
	recurring(false)
	recurring(true)
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/production_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	var t=m.town_world.town
	var tr=t.trade
	t.buy_plot()
	t.money=3000
	t.civic.xp_total=900
	t.civic.skills={"Builder":3}
	t.civic.shipping=true
	t.minute=1300
	var cm=m.campaign.community
	for i in 17: t._new_crate("store",Vector2.ZERO)
	check(t.count("store")==16 and t.count("loose")==1,"Shed overflow remains recoverable")
	var j=0
	m.build_mode.spawn_by_id("generator","furniture",Vector3i(16,12,0))
	for id in ["warehouse","extension","depot","vents","icehouse","compost","ice_hold","bakery","chips"]:
		m.build_mode.spawn_by_id(id,"furniture",Vector3i(4+j*3,10,0))
		cm.scan()
		check(cm.count(id)==1,"Place "+id)
		if id=="extension": check(t.storage_limit()==80,"Annex capacity")
		if id=="warehouse": check(t.storage_limit()==40,"Warehouse capacity")
		j+=1
	check(t.storage_limit()==120,"Expanded capacity")
	var x=t.crates_at("store")[0]
	t.minute+=60.
	check(tr.age(x)==30.,"Cold storage halves aging")
	t._move(x,"loose")
	t.minute+=10.
	check(tr.age(x)==40.,"Moving fruit preserves cooling")
	x.born=tr.now()-2880
	check(tr.stage(x)==2,"Overripe at 48h")
	x.born=tr.now()-4320
	tr.tick()
	check(x.at=="spoiled","Spoiled at 72h")
	for i in 3: t._new_crate("spoiled",Vector2.ZERO)
	check(t.fertilize() and t.growth_period(t.plants()[0])<t.grow_minutes() and t.count("spoiled")==0,"Compost boosts growth")
	t.civic.fleet=["schooner","coaster"]
	var daily=order(t,"miami",40,6)
	daily.daily=8
	daily.first_day=2
	for i in 7: t._new_crate("ship",Vector2.ZERO)
	var risk=Production.overview(m.campaign,t)[0]
	check(risk.tone=="risk" and risk.due==1 and risk.orders[0][4]=="Short 1","Show the one-crate daily miss, not the full five-day balance")
	for fruit in t.crates_at("ship"): t._move(fruit,"landed")
	var o=order(t,"houston",10,3)
	tr.assign_load(1,o.id,6,true)
	for i in 10: t._new_crate("ship",Vector2.ZERO)
	var f=Production.forecast(t)
	check(f.ready.slice(0,3)==[10,6,4],"Manifest predicts six express crates")
	m.campaign.journal_map()
	var panel=m.management.panel
	check(panel.page=="Ledger","Default dashboard")
	panel.open("Production")
	var saved=JSON.stringify(t.save_state())
	var preview=panel.Investment
	for req in [["job","chencho","farmer"],["boat","coaster"],["facility","icehouse"],["upgrade","wax"]]:
		var changes=preview.compare(panel,req)
		check(not changes.is_empty() and changes.rows.size()>=3,"Compare "+req[0])
	check(saved==JSON.stringify(t.save_state()),"Hover comparisons leave live state untouched")
	var sections=panel.body.find_children("*","Button",true,false)
	for b in sections:
		if b.text=="Farm":
			b.pressed.emit()
			break
	check(panel.body.find_children("*","Button",true,false).any(func(b):return b.text=="Inspect grove"),"Farm detail renders grove controls")
	for b in panel.body.find_children("*","Button",true,false):
		if b.text=="Dispatch":
			b.pressed.emit()
			break
	var controls=panel.body.find_children("*","Button",true,false)
	check(controls.any(func(b):return b.text=="+ Reserve"),"Routing and reserve controls rendered")
	var prior=t.reserve
	for b in controls:
		if b.text=="+ Reserve":
			b.pressed.emit()
			break
	check(t.reserve==prior+1,"Reserve button updates the simulation")
	for title in panel.TABS:
		if title!="Skills":panel.open(title)
	panel.open("Production")
	for b in panel.body.find_children("*","Button",true,false):
		if b.text=="Shops":
			b.pressed.emit()
			break
	var builds=panel.body.find_children("*","Button",true,false).filter(func(b):return b.text.begins_with("Build Platanera Rum"))
	if builds: builds[0].pressed.emit()
	check(m.management.building and m.management.build.current_def().id=="rum","Production shortcut selects the matching shop")
	panel.open("Manifest")
	var save=JSON.parse_string(JSON.stringify(t.save_state()))
	t.load_state(save)
	check(tr.orders_for(1).get("fast",false) and t.storage_limit()==120,"Manifest and facilities saved")
	t.day+=1
	t.minute=0
	var start=t.money
	tr._sail()
	check(t.civic.dispatch.out==6 and tr.voyages.size()==1 and tr.voyages[0].arrive==2879,"Actual load and arrival match express plan")
	check(start-t.money==48,"Daily crew, fuel and express fee")
	tr.charge_fleet()
	check(start-t.money==48,"No double charge")
	tr.toggle_layup(0)
	check(not tr.in_service(0,tr.now()),"Mothball at pier")
	var league=m.company.competition
	m.company.s.invited=true
	league.launch()
	league.race.open_market(4)
	check(league.race.state.deals.any(func(b):return b.order.get("daily",0)==8 and b.order.first_day==5 and b.order.ship_by==9),"Day four opens a five-day supply tender")
	var enemy=preload("res://scripts/combat/alien.gd")
	check(not enemy.notices_motion(6,-1,2,true) and enemy.notices_motion(6,-1,2,false),"Crouching silences footsteps behind a patrol at 6 m")
	check(enemy.notices_motion(12,1,2,true) and not enemy.notices_motion(12,-1,0,false),"Facing and movement matter")
	var general=preload("res://scripts/town/general.gd")
	var rules={"reserve_limit":100}
	check(general.total(rules,4,"")==24 and general.total(rules,7,"")==40 and general.total(rules,5,"")==0,"Garrison calendar")
	check(range(7).map(func(n):return league.battle_size(n))==[8,11,14,17,20,25,30],"Village scaling")
	var village=league.s.villages[0]
	village.seen[1]=true
	village.bids[1]=4
	village.contested=true
	village.paid=true
	village.defense_at=league.now()+1440
	league.s.firms[1].defense=30
	league.relief(village)
	check(village.owner==-1,"Rival needs time to respond")
	village.defense_at-=720
	league.relief(village)
	check(village.owner==-1,"No rival takeover inside the 24-hour check-in period")
	village.defense_at=league.now()-30
	village.public_at=village.defense_at
	for i in range(1,4): league.s.firms[i].defense=100
	league.relief(village)
	check(village.owner>0 and not village.has("paid"),"Rival wins an unanswered defense after the countdown")
	var specialist=league.s.heroes[0]
	specialist.found=-1
	league.discover(specialist,2)
	check(league.score(specialist,2)>=league.Rules.FINDER,"Rival gets discovery points")
	var worker=t.person("chencho")
	worker.hired=true
	t.assign(worker.id,"farmer",-1,true)
	var preview_move=preview.compare(panel,["job",worker.id,"shipper"])
	check(preview_move.rows.any(func(row):return row[0]=="New orders after 15m" and row[2]>row[1]),"New sales bonus visible before changing roles")
	t.assign(worker.id,"idle")
	t.minute+=70.
	check(t.assign(worker.id,"shipper"),"Idle staff can pick a job after grace expires")
	t.day=3
	t.crates.clear()
	for p in t.home_guards(): p.watch="dock"
	for idx in 10: t._new_crate("store",Vector2.ZERO)
	m.survivor.global_position=m.expedition.VL.at(m.expedition.VL.DOCK)
	check(m.expedition.at_home(),"Pier counts as home")
	m.expedition.away_events(true)
	check(t.count("store")==10,"No thieves at home")
	m.expedition.away_events(false)
	m.expedition.away_events(false)
	check(t.count("store")==6 and t.count("stolen")==4,"One raid of four on day three")
	m.company.s.horse=true
	for idx in 2: t._new_crate("pack",Vector2.ZERO)
	m.expedition.dispatch_pack()
	t.minute+=59
	m.expedition.away_events(false)
	check(t.count("donkey")==2,"Freight in transit")
	t.minute+=1
	m.expedition.away_events(false)
	check(t.count("store")==8 and t.civic.has("pack_eta"),"Cargo home in one hour, donkey waits")
	m.expedition.away_events(true)
	check(not t.civic.has("pack_eta"),"Donkey available at home")
	panel.history_visible=true
	panel.open("Tasks in progress")
	check(t.civic.wire_history[0][1]=="CANELA ARRIVED","Telegram history newest first")
	t.day=5
	for idx in 8: t._new_crate("store",Vector2.ZERO)
	for p in t.home_guards(): t.assign(p.id,"idle",-1,true)
	m.expedition.away_events(false)
	check(t.count("stolen")==10,"Six thieves on Day 5")
	print("PRODUCTION FAILURES ",failures)
	quit(failures)
