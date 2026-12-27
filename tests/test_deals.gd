extends SceneTree
## The third December list: the village's terms, gentler falls, yields, variety orders, the new
## specialist's banner, what's left to do today, sleep, Hale's trinkets and the stand in the ledger.
const VL=preload("res://scripts/world/village_layout.gd")
const Data=preload("res://scripts/combat/combat_data.gd")
var fails:=0
var m:Node

func check(ok:bool,what:String) -> void:
	print(("PASS " if ok else "FAIL ")+what)
	if not ok: fails+=1

func _initialize() -> void: run.call_deferred()

func total(list:Array) -> int: return list.reduce(func(a,b):return int(a)+int(b),0)

func run() -> void:
	m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/deals_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	m.survivor.use_device_input=false
	m.story._accept()
	var t=m.town_world.town
	var tr=t.trade
	var card=m.story.card
	var league=m.company.competition
	t.buy_plot()
	t.civic.shipping=true
	t.civic.first_signed=true
	m.story.beats["raid_1"]=true
	for p in t.people: if p.id in ["chencho","tomas","lupe","beto","nico","nena"]: p.arrives=1
	m.day.first_due=-2.
	m.company.s.invited=true
	m.company.s.met=true
	league.launch()
	card.close()
	for w in [1,2]:
		m.day.clock.day=w
	t.day=2
	m.day.clock.minute=600.
	t.minute=600.
	m.town_world._last_minute=600.
	t.money=500
	tr.offers=[]

	# Falls: a quarter of what they were.
	check(is_equal_approx(float(Data.fall().per_mps),1.5),"A fall hurts a quarter as much")

	# The village's terms.
	var v:Dictionary=league.s.villages[0]
	v.seen[0]=true
	v.found=0
	v.owner=0
	league.partner(v)
	league.refresh()
	var people:int=t.present().size()
	check(tr.sharing()==0 and int(t.civic.partners)==1,"A partner's slot at once, their 3% not yet")
	league.ui.show("Council",0)
	check(not card.choose("Welcome new citizens"),"Nobody chosen: the button is locked")
	var quiet:=[]
	for i in v.picks.size(): if not v.picks[i].star: quiet.append(i)
	for i in 3: league.pick(v,quiet[i])
	league.pick(v,quiet[2])
	check(league.picked(v)==2,"You can change your mind")
	league.pick(v,quiet[2])
	card.refresh()
	check(t.present().size()==people,"Choosing moves nobody")
	check(card.choose("Welcome new citizens") and "3 of our citizens in exchange for 3% of your future contract revenue. Do you agree?" in str(card.spec.items),"They name their terms")
	check(card.choose("Not yet") and v.has("picks"),"Not yet is allowed")
	card.choose("Welcome new citizens")
	check(card.choose("Yes, welcome them") and t.present().size()==people+3 and not v.has("picks"),"Yes: three more people there and then")
	check(tr.sharing()==1 and not card.is_open,"and their 3% begins")
	check(v.residents.all(func(id):return int(t.person(id).arrives)<=t.day and t.hire(id,"farmer")),"They can start work the same minute")
	for id in v.residents: t.dismiss(id)

	# Expected yield.
	for id in ["chencho","tomas"]: t.hire(id,"farmer")
	for i in 3: t._new_crate("store",VL.STOREHOUSE)
	for c in t.crates: c.born=tr.now()-30.
	var panel=m.management.panel
	# A prior sale enables automatic deliveries. Tonight's ship leaves at midnight.
	var completed=tr.starter(0,1)
	completed.merge({"state":"done","landed":4,"paid":20},true)
	tr.contracts.append(completed)
	var before:Dictionary=panel.yield_plan(t,tr.capacity_plan())
	var id:int=t.crates_at("store")[0].id
	m.story.open_crate(id)
	var after:Dictionary=panel.yield_plan(t,tr.capacity_plan())
	check(after.grown==before.grown and after.balance[0].used==before.balance[0].used+1 and after.balance[0].adjust==before.balance[0].adjust,"Opening stored fruit changes next dispatch stock, never new production")
	t._new_crate("store",VL.STOREHOUSE).born=tr.now()-3000.
	before=panel.yield_plan(t,tr.capacity_plan())
	m.story.open_crate(int(t.crates_at("store")[-1].id))
	after=panel.yield_plan(t,tr.capacity_plan())
	check(after.carried[0]==before.carried[0]-1 and after.left[4]==before.left[4],"Consuming a reserve crate ties up one more fresh crate until the old one would have spoiled")
	tr.contracts.erase(completed)
	# A ripe bunch you cut and eat yourself, with more trees than farmers.
	for q in t.plots:
		if q.planted: t.chop(q.i)
	for i in 20:
		t.suckers+=1
		var at:int=t.next_free_plot()
		if at<0 or not t.plant_at(at): t.suckers=0; continue
		t.plots[at].due=0
		t.plots[at].growth=.5
	t._mind()
	var mine:Dictionary=t.minded_plants()[0]
	mine.growth=1.
	t._restage(mine)
	before=panel.yield_plan(t,tr.capacity_plan())
	m.story.open_crate(t.harvest(int(mine.i)))
	after=panel.yield_plan(t,tr.capacity_plan())
	check(total(after.grown)==total(before.grown) and after.balance[0].used==before.balance[0].used+1,"Eating a harvest changes stock, not production. %d → %d crates expected over six days (%d trees)"%[total(before.grown),total(after.grown),t.plants().size()])

	# Rival discoveries open a competitive order for every grower.
	var race=league.race
	race.discovered("Cavendish",1,2)
	race.trade_day(3)
	race.open_market(3)
	var special:Array=race.state.deals.filter(func(b):return b.order.strain=="Cavendish")
	check(special.size()==1,"Next day fruit tender")
	var b=special[0]
	check("Research" in race.bid_problem(b),"Research before bidding")
	league.s.tree.known.append("Cavendish")
	league.refresh()
	check(race.bid_problem(b)!="","Research alone cannot cover a tender without enough fruit")
	var supply=[]
	for j in 10:
		var fruit=t._new_crate("ship",VL.DOCK)
		fruit.strain=b.order.strain
		supply.append(fruit)
	race.bid(b,-4)
	var quote=b.price
	race.bid(b,0)
	check(quote==race.Markets.band("Cavendish")[1]-4 and b.bids[0]==quote,"Bid accepted against fresh, dated cargo")
	var sample=supply.front()
	var early=tr.manifests([b.order],[sample],tr.next_sailing(),{b.order.id:{"left":10}},tr.fleet())
	check(early.is_empty(),"Pre-award fruit cannot depart")
	m.day.clock.day=4
	m.day.clock.minute=480.
	t.day=4
	t.minute=480.
	m.town_world._last_minute=480.
	race.tenders()
	var o:Dictionary=b.order
	check(o in tr.contracts and o.price==quote and o.crates==10,"Winning bid is signed at the quoted price")
	for i in 4: t._new_crate("ship",VL.DOCK)
	var plain:Dictionary=tr._offer_from(tr.port("miami"),"Plain",4,5,3.)
	tr.offers.append(plain)
	tr.accept(plain.id)
	tr.set_loading(plain.id)
	t.civic.fleet=["schooner","schooner"]
	var loads:Array=tr.manifests([plain,o],t.crates_at("ship"),tr.next_sailing(),{plain.id:{"left":4},o.id:{"left":10}},tr.fleet())
	check(loads.size()==2 and loads[0].take.all(func(x):return x.get("strain","")=="") and loads[1].take.size()==10,"Ordinary orders leave the special fruit alone")
	for x in t.crates_at("ship"): t._move(x,"fired")

	# Today's pitches and promises.
	var h:Dictionary=league.s.heroes.filter(func(x):return x.owner==-1)[0]
	league.discover(h,0)
	league.pitch(h,0)
	league.promise(h,"job")
	league.ui.show("Specialists")
	var words:=[]
	for l in card._root.find_children("*","Label",true,false): words.append(l.text)
	check("2/3" in words and "1/2" in words and "Pitches\nleft today" in words,"The page counts what's left today: 2/3 and 1/2")
	card.close()

	# You win them.
	league.s.cheer=[]
	league.hire(h,0)
	league.cheer()
	check(card.is_open and card.spec.has("screen") and card.spec.screen.person==h,"%s's banner"%h.name)
	for i in 5: await process_frame
	check(card.choose("Assign to job") and card.is_open and m.campaign.section=="Hiring" and panel.worker==h.uid,"Assign to job opens Hiring at them")
	card.close()
	check(league.s.cheer.is_empty(),"Once only")

	# Sleep.
	check("Wobbly" in m.story.rest_note(120.) and "Shorter sprints" in m.story.rest_note(120.),m.story.rest_note(120.))
	check("Shorter" in m.story.rest_note(300.) and not "Wobbly" in m.story.rest_note(300.),m.story.rest_note(300.))
	check("Full sprints" in m.story.rest_note(360.) and "85%" in m.story.rest_note(360.),m.story.rest_note(360.))
	check("Fully rested" in m.story.rest_note(420.),m.story.rest_note(420.))
	check(m.story.sleep_options().items.size()==10,"One hour to ten")
	m.survivor.global_position=VL.at(VL.PLAZA)+Vector3.UP
	var most:float=m.survivor.health.max_health
	m.survivor.health.health=1.
	if m.story.sleep_problem()=="":
		m.story.sleep_now(2)
		check(m.survivor.exhausted and m.survivor.tired and m.survivor.health.health<most*.4,"Two hours: worn out, shaky, %d health"%m.survivor.health.health)
		m.survivor.health.health=1.
		m.story.sleep_now(5)
		check(m.survivor.tired and not m.survivor.exhausted,"Five: steady, but short of breath")
		m.survivor.health.health=1.
		m.day.clock.day=3   # a fresh morning: no bugle for hours
		m.day.clock.minute=420.
		t.day=3
		t.minute=420.
		m.town_world._last_minute=420.
		m.story.sleep_now(7)
		check(not m.survivor.tired and m.survivor.health.health>=most-.5,"Seven: right as rain (tired %s, %d health of %d, awake %d, %s)"%[m.survivor.tired,m.survivor.health.health,most,t.civic.awake,m.day.clock.label()])
	else: check(false,"Can't sleep: "+m.story.sleep_problem())
	card.close()

	# Hale's trinkets.
	t.money=100
	m.story.open_dock()
	check(card.choose("Necklace: Buy 1") and t.civic.necklace==1 and t.money==90,"A necklace for $10")
	check(card.choose("Crystal: Buy 1") and t.civic.crystal==1 and t.money==80,"A crystal for $10")
	card.close()

	# The stand, day after day, with the farmers hauling to the dock.
	t.civic.shops={"stand":[VL.PLAZA.x+6,VL.PLAZA.y]}
	t.hire("nena","stand")
	var book:Dictionary=panel.ledger(t)
	var row:Array=book.revenue.filter(func(r):return "Banana stand" in r[0])[0]
	check(range(1,5).all(func(k):return int(row[1][k])>0),"The ledger has the stand every day: "+str(row[1]))
	check(int(book.income[2])>=int(row[1][2]),"and counts it in revenue")
	var takings:=[]
	for day in range(t.day+1,t.day+6):
		t.day=day
		t.money=maxi(t.money,100)
		t.minute=0.
		t.owed=0
		while t.minute<1439.: t.tick(.5,1.); t.minute+=1.
		takings.append(t.Shops.stand_today(t))
	check(takings.all(func(n):return n>0),"and it really sells every day: "+str(takings))
	t.minute=700.
	book=panel.ledger(t)
	row=book.revenue.filter(func(r):return "Banana stand" in r[0])[0]
	check(int(row[1][0])>=t.Shops.stand_today(t),"Today: $%d taken, $%d by tonight"%[t.Shops.stand_today(t),row[1][0]])
	print("DEALS FAILURES ",fails)
	var save_path=m.save_path
	current_scene=null
	m.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(save_path)
	quit(fails)
