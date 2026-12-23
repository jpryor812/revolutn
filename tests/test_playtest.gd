extends SceneTree
## The December play-test list: noon sailings, salespeople, level 1 orders, recruiting days, raises,
## looting, dock crates, guard posts, quest circles and village fights that end.
const VL=preload("res://scripts/world/village_layout.gd")
const R=preload("res://scripts/town/recruiting.gd")
const Town=preload("res://scripts/town/town.gd")
const Turrets=preload("res://scripts/town/peel_turrets.gd")
var fails:=0
var m:Node

func check(ok:bool,what:String) -> void:
	print(("PASS " if ok else "FAIL ")+what)
	if not ok: fails+=1

func _initialize() -> void: run.call_deferred()

func trade_rules() -> void:
	var t:=Town.new()
	var tr:=t.trade
	t.civic.fleet=["schooner"]
	check(tr.ports().all(func(p):return is_equal_approx(fmod(tr.voyage_minutes(p),1440.),0.)),"Every trip takes whole days")
	check(is_equal_approx(fmod(tr.next_sailing(),1440.),720.),"Boats leave at noon")
	var easy:=true
	for day in range(1,16):
		t.day=day
		t.minute=400.
		tr.offers=[]
		tr.contracts=[]
		tr._offered_day=0
		tr.morning()
		var fits:Array=tr.offers.filter(func(o):return tr.tier(o.port)==0 and int(o.ship_by)>=day and tr.hold_room(o)>=int(o.crates))
		if fits.is_empty(): easy=false
		if day<=5 and tr.offers.any(func(o):return tr.tier(o.port)>0 or tr.hold_room(o)<int(o.crates)): easy=false
	check(easy,"A level 1 order a schooner can carry every day, and nothing else before day 6")
	t.day=8
	t.minute=400.
	var big:Dictionary=tr._offer_from(tr.port("havana"),"Buyer",38,4,0.)
	tr.set_ship_by(big,9)
	tr.offers=[big]
	tr.contracts=[]
	check(tr.hold_room(big)==36 and not tr.accept(big.id) and "36 of these 38" in tr.sign_problem(big.id),"38 crates in two sailings is more than a schooner can carry: "+tr.sign_problem(big.id))
	t.civic.fleet=["schooner","schooner"]
	check(tr.accept(big.id),"Two schooners can")
	# Salespeople.
	var nico:Dictionary=t.person("nico")
	nico.arrives=1
	t.hire("nico","shipper")
	var lv:int=t.level(nico,"shipper")
	check(t.sales_bonus()==2*lv and t.JOB_NAMES.shipper=="Salesperson","A level %d salesperson adds %d%%"%[lv,t.sales_bonus()])
	var o:Dictionary=tr._offer_from(tr.port("miami"),"Buyer",10,5,0.)
	tr.set_ship_by(o,10)
	tr.offers=[o]
	var want:int=50+roundi(50*t.sales_bonus()/100.)
	check(tr.total(o)==want and tr.accept(o.id) and int(o.bonus)==t.sales_bonus(),"It's on the offer and fixed when you sign")
	t.dismiss("nico")
	var cash:int=t.money
	o.landed=10
	tr._complete(o)
	check(t.money==cash+want,"And it's what they pay ($%d)"%want)
	# Trees.
	for p in t.people:
		if p.hired: t.dismiss(p.id)
	check(t.grow_minutes()==360.,"Six hours a crate with no farmers")
	var two:Array=t.people.filter(func(p):return int(p.arrives)<=t.day).slice(0,2)
	for i in 2:
		t.hire(two[i].id,"farmer")
		two[i].talent="guard"
		t.civic.xp[two[i].id+"farmer"]=16*[3,5][i]
	check(t.farmer_levels()==10 and t.grow_minutes()==260.,"Levels 4 and 6 take off 100 minutes")
	for p in t.people:
		p.arrives=1
		if not p.hired: t.hire(p.id,"farmer")
		t.civic.xp[p.id+"farmer"]=96
	check(t.grow_minutes()==120. or t.farmer_levels()<24,"Never under two hours")

func run() -> void:
	trade_rules()
	m=load("res://scenes/main.tscn").instantiate()
	m.save_path="user://playtest-test.json"
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	m.survivor.use_device_input=false
	var c:Node=m.company
	var g:Node=c.competition
	var t:RefCounted=c.home
	m.story._accept()
	t.buy_plot()
	t.civic.shipping=true
	t.money=5000
	c.clock.day=12
	t.day=12
	m.day.first_due=-1.
	m.expedition.reset()
	c.s.invited=true
	g.launch()

	# Village defense by number.
	var k:int=R.topic("defense")
	check(R.GRADES[R.grade(k,5)]=="D" and R.GRADES[R.grade(k,10)]=="C" and R.GRADES[R.grade(k,20)]=="B" and R.GRADES[R.grade(k,30)]=="A","Defense: 5 D, 10 C, 20 B, 30 A")
	check(g.amount(k)==int(m.campaign.community.levels()[3][1]) and not "%" in R.amount_text(k,12),"Counted as the number on the Settlement page")

	# Recruiting days.
	var day:=int(g.DAY)
	var h:Dictionary=g.s.heroes[0]
	var today:int=g.now()/day*day
	h.found=today-day+1300   # found late yesterday
	h.by=0
	h.owner=-1
	h.bids=[6,0,0,0]
	h.ai=[9,9,9,9]
	check(g.round_for(h)==1 and g.pitches_left(h)==3,"Found late yesterday: today is day 2, with three fresh pitches")
	check(not g.to_do().is_empty(),"The reminder has something to say")
	m.hud.set_pitches(g.to_do(),m._open_heroes)
	check(m.hud.pitch_button.visible and "pitch" in m.hud.pitch_button.text,m.hud.pitch_button.text)
	m.hud.pitch_button.pressed.emit()
	check(m.story.card.is_open and g.ui.page=="Specialists","Clicking it opens the specialists")
	m.story.card.close()
	h.found=today-3*day+1300
	check(g.open(h) and g.round_for(h)==3 and g.closes(h)==today+day,"Day 4 lasts until midnight")
	h.found=today-4*day+1300
	g.promise(h,"job")
	h.deals[0]=[{"id":"job","turn":0,"down":0,"rest":0,"points":10}]
	check(not g.open(h) and g.deciding(h) and g.answers(h)==today+420,"Closed at midnight, answer at 7 am")
	c.clock.minute=300.
	t.minute=300.
	g.last_tick=-1
	g.tick()
	check(h.owner==-1,"No answer before 7")
	c.clock.minute=425.
	t.minute=425.
	g.last_tick=-1
	g.tick()
	check(h.owner==0,"The answer comes at 7")

	# Pay: a floor, plus 50 cents a level.
	var p:Dictionary=t.person(h.uid)
	check(is_equal_approx(g.salary(h),6.),"Signed at $6")
	t.civic.xp[p.id+"logger"]=int(t.civic.xp.get(p.id+"logger",0))+16
	check(is_equal_approx(g.salary(h),6.) and g.upkeep()==6,"No raises: what they signed for")
	t.civic.xp[p.id+"logger"]=0
	check(g.salary(h)>=6.,"It never goes below what they signed for")

	# A recruiter without a radio tower works elsewhere until there is one.
	p.only="recruiter"
	p.job="idle"
	t.civic.radios=0
	check(m.story._job_buttons(p).size()==7,"Seven jobs on the talk card before the crew page was ever opened")
	var book=m.story.crew_book
	check(t.assign(p.id,"farmer") and "radio" in book.job_block(p,"recruiter").to_lower(),"No tower: other jobs are open, Recruiter is locked")
	t.civic.radios=1
	check(not t.assign(p.id,"guard") and t.assign(p.id,"recruiter"),"With a tower the promise holds and they can take the job")
	check("recruiter" in book.job_list() and m.story._job_buttons(p).any(func(b):return b.job=="recruiter"),"Recruiter is on the chart and the talk card")
	p.only=""

	# Guards: a turret of their own.
	var guard:Dictionary=t.people.filter(func(x):return x.hired and x.id!=p.id)[0] if t.people.any(func(x):return x.hired and x.id!=p.id) else t.present()[0]
	if not guard.hired: t.hire(guard.id,"guard")
	t.assign(guard.id,"guard")
	t.stations={"1,1":Vector2(5,5)}
	check(t.man_turret(guard.id,"1,1") and t.post_at(guard)==Vector2(5,5),"A guard stands at the turret you gave them")
	check(m.campaign.posts(guard).buttons.size()==4,"Front path, dock, tower and turret on their card")
	t.watch(guard.id,"dock")
	check(not guard.has("station") and t.lookout("dock").id==guard.id,"And goes to the dock when told")

	# Crates on the dock are still yours.
	var crate:Dictionary=t._new_crate("ship",VL.DOCK)
	check(t.take_crate(crate.id) and crate.at=="hands","Take one back off the pier")
	t._move(crate,"ship")
	m.survivor.global_position=VL.at(m.town_world.SHIPPED)+Vector3.UP*.3
	var near:Array=m.interactions.options(m.town_world.SHIPPED)
	check(near.any(func(o):return o.key=="pier" and o.has("alt")),"E takes it, O opens it")
	check(t.open_crate(crate.id) and crate.at=="fired","Open one on the pier")

	# Everyone you beat leaves a bag, once.
	var bags:int=t.civic.drops.size()
	var squad:Array=m.director.spawn_squad("assault",2,m.survivor.global_position,m.survivor.global_position,4.)
	m.campaign.drop_from(squad[0])
	m.campaign.drop_from(squad[0])
	check(t.civic.drops.size()==bags+1,"One bag each, however often he gets up")
	var rich:=0
	t.civic.drops=[]
	for i in 600: m.campaign.drop(Vector2(i%20,i/20))
	for b in t.civic.drops:
		if b.loot!="": rich+=1
	check(rich>150 and rich<250,"About a third carry a watch or necklace (%d of 600)"%rich)
	var plain:Dictionary=t.civic.drops.filter(func(b):return b.loot=="")[0]
	var watches:int=int(t.civic.watch)+int(t.civic.get("necklace",0))
	m.campaign.collect(plain)
	check(int(t.civic.watch)+int(t.civic.get("necklace",0))==watches,"A bag without one gives none")
	t.civic.drops=[]
	for a in squad: m.director.despawn(a)

	# Jungle requests.
	for n in g.s.villages.size():
		var v:Dictionary=g.s.villages[n]
		v.seen[0]=true
		v.owner=-1
		v.tasks=[{"key":"mule","done":false},{"key":"medicine","done":false}]
		for q in v.tasks:
			var spot:Vector2=g.quest_spot(n,q)
			var far:float=spot.distance_to(g.place(n+3))
			check(far>=40. and far<=111. and g._walkable(g.place(n+3),spot,false),"%s: %s is %d m off, on a walkable line"%[v.name,q.key,far])
	check(g.quest_rings().is_empty(),"No search circles before choosing a request")
	g.toggle_tracking(g.s.villages[0],g.s.villages[0].tasks[0])
	check(g.quest_rings().size()==1,"One village search circle at a time")
	for ring in g.quest_rings(): if ring.r<19.: check(false,"The circle must cover the spot")
	var v0:Dictionary=g.s.villages[0]
	m.survivor.global_position=c.scene.point(g.quest_spot(0,v0.tasks[0]))+Vector3(2,.3,0)
	for i in 8: await physics_frame
	c.here=Vector2(m.survivor.global_position.x,m.survivor.global_position.z)
	g.field_tasks()
	check(g.props.has("0:mule"),"The mule is standing there")

	# A village fight always ends.
	m.survivor.health.max_health=1e9
	m.survivor.health.health=1e9
	var spot:Vector2=g.place(3)
	m.survivor.global_position=c.scene.point(spot)+Vector3.UP*.3
	var lost:Array=m.director.spawn_squad("assault",2,c.scene.point(spot+Vector2(60,0)),c.scene.point(spot),3.)
	g._fights[0]=lost
	v0.paid=true
	v0.defense_at=0.
	v0.fight_started=g.now()
	c.here=spot
	g._village_fights()
	check(lost[0].has_meta("last") and not g.fight_status().is_empty(),"The last few are marked: "+str(g.fight_status()[0] if not g.fight_status().is_empty() else ""))
	for a in lost: a.set_meta("lost",[Vector2(a.global_position.x,a.global_position.z),g.now()-60,a.health.health])
	g._village_fights()
	await physics_frame
	g._village_fights()
	check(v0.owner==0,"Stuck ones give up and the village is won")

	# The banana stand: a vendor or nothing, and a better salesperson draws a bigger crowd.
	var Shops=preload("res://scripts/town/shops.gd")
	t.civic.shops={"stand":[10,10]}
	t.civic.shop_sales={}
	t.alarm=false
	t.reserve=0
	for id in ["stand"]:
		for who in t.with_job(id): t.assign(who.id,"idle")
	t.minute=700.
	for i in 12: t._new_crate("store",Vector2.ZERO)
	var till:int=t.money
	for i in 30: Shops.run(t)
	check(t.money==till and Shops.visitors(t,"stand")==0,"Nobody at the stand, nothing sold")
	var ines:Dictionary=t.person("ines")
	ines.arrives=1
	t.money+=50
	t.hire("ines","stand")
	check(ines.job=="stand","Vendor hired")
	var villages:int=t.civic.get("partners",0)
	t.civic.partners=0
	var ranges:=[]
	for lv in [1,2,3,4]:
		t.civic.xp["inesshipper"]=16*(lv-1)
		ranges.append(Shops.crowd(t,ines))
	check(ranges==[Vector2i(10,15),Vector2i(15,20),Vector2i(20,25),Vector2i(25,30)],"Customers by sales level "+str(ranges))
	t.civic.xp["inesshipper"]=0
	till=t.money
	t.minute=480.
	while t.minute<1200.:
		Shops.run(t)
		if t.count("store")<3: t._new_crate("store",Vector2.ZERO)
		t.minute+=1.
	var sales:Dictionary=t.civic.shop_sales.stand
	check(sales.sales>=10 and sales.sales<=15 and t.money-till>=sales.sales,"A level 1 day: %d customers, $%d"%[sales.sales,t.money-till])
	check(int(t.civic.xp.inesshipper)==0,"Selling doesn't change anyone's level")
	check(m.story._shop_row(ines).size()==1,"The talk card offers the stand")
	t.civic.partners=villages

	# Captives: still yours to free short of the stone bridge, gone once he sets foot on it.
	var raid=m.town_world.raid
	var nena:Dictionary=t.person("nena")
	raid.begin({"port":3},false,false)
	m.survivor.global_position=VL.at(Vector2(0,-60))
	var thief:Dictionary=raid.soldiers[0]
	thief.phase="home"
	thief.erase("still")
	c.front.pick_up(thief,"nena")
	thief.who.global_position=VL.at(Vector2(0,raid.ON_BRIDGE+6.))
	raid._command(thief)
	check(thief.captive=="nena" and not c.front.state.held.has("nena"),"Before the bridge you can still save her")
	thief.who.global_position=VL.at(Vector2(0,raid.ON_BRIDGE-1.))
	raid._command(thief)
	check(thief.captive=="" and c.front.state.held.has("nena"),"On the bridge she is gone")
	check(not is_instance_valid(thief.who) or thief.who.is_queued_for_deletion() or not thief.who.is_inside_tree(),"And he leaves with her")

	print("PLAYTEST FAILURES ",fails)
	DirAccess.remove_absolute(m.save_path)
	quit(fails)
