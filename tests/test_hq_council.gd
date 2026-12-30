extends SceneTree
const Council=preload("res://scripts/hq/council.gd")
var failures=0
var s={"seed":220,"orders":0,"wins":0,"built":0,"happy":45,"week":1,"wood":40,"metal":17,"ammo":20,"cash":9000,"villages":[],"vehicles":[],"rivals":[]}
var battle=false
var mission=""
var time=0.
var combat={"player":{"position":Vector3(0,0,10)}}
var actions=[]
var staffed=true
var free_slots=100
func player_count():return 12
func population():return player_count()
var scout={"role":"scout","scout_focus":"village","level":2}
var other={"role":"scout","scout_focus":"specialist","level":10}
var race=self
var leads=0
var both=false
func open_contest():leads+=1
func arrive():pass
func workers(_job):return ([scout,other] if both else [scout]) if staffed else []
func power(_job):return 2 if staffed else 0
func sites(k):return [1] if k=="scout" else []
func now():return time
func reward(k,n):
	if k=="crates":
		n=mini(free_slots,n)
		free_slots-=n
	s[k]=s.get(k,0)+n
	return n
func visit(which):mission=which
func fight(_mode,_n):battle=true
func leave_site():
	battle=false
	mission=""
func show_page(_k):pass
func earn(_n):pass
func note(_words):pass
func pay(amount):
	if amount>s.cash:return false
	s.cash-=amount
	return true
func pause_event(_title,_body,options):actions=options
func check(value,what):
	print("PASS " if value else "FAIL ",what)
	if not value:failures+=1

func _initialize():
	for i in 3:s.rivals.append({"name":"Firm","cash":10000,"partners":0})
	var council=Council.new()
	council.setup(self)
	var types=s.villages.map(func(x):return x.kind)
	for key in Council.DISTRICTS:
		check(types.count(key) in [1,2,3],"District type bounds "+key)
	check(s.villages.all(func(x):return x.population>=15 and x.population<=50),"Starting population range")
	var v=s.villages.front()
	v.kind="fish" # Exercise the fishing perk regardless of seeded district order.
	check(council.search_time()==72. and is_inf(council.search_time("specialist")),"One scout covers only one assignment")
	both=true
	staffed=false
	council.tick(24)
	check(not v.seen,"No unstaffed office discovery")
	staffed=true
	council.tick(71)
	check(not v.seen,"Office requires three staffed days")
	council.tick(1)
	check(v.seen and council.eligible().is_empty(),"First lead early; gates on later villages")
	council.tick(0.)
	check(leads==1 and council.search_time("specialist")==180. and council.search_time()==276.,"Specialist and village surveys run independently")
	both=false
	actions[0][1].call()
	check(mission=="village","Travel from scout report")
	actions=[]
	council.interact()
	check(not actions,"No remote pledge")
	combat.player.position=Vector3(0,0,-8)
	council.interact()
	actions[0][1].call()
	check(battle and s.cash==8780 and s.wood==32 and not v.partner,"Paid pledge requires defense")
	council.result(false)
	leave_site()
	council.visit(0)
	check(not mission and not v.partner,"Failed defense regroup")
	time=24
	council.visit(0)
	council.interact()
	actions[0][1].call()
	battle=false
	council.result(true)
	check(not v.partner and v.defended,"Defense reserves the meeting, not the revenue share")
	check(council.sign_pact(0) and not council.sign_pact(0),"Agree to a single pact")
	for era in 4:
		s.era=era
		var levels=[]
		for j in 8:levels.append_array(council.volunteer_levels(0,j,j<2))
		check(levels.min()==[2,2,2,3][era] and levels.max()==[3,4,5,6][era],"Worker levels follow office era %d"%era)
	leave_site()
	check(v.partner and v.stock==36 and s.cash==8780,"Win without duplicate investment")
	check(v.migrants==5 and v.population>=v.migrants+10,"Five movers available with ten remaining")
	check(council.market_demand()==12+v.population,"Partner residents contribute daily demand")
	v.stock-=12
	council.tick(.25)
	check(v.collected==12 and s.crates==3,"Only delivered freight earns supplies")
	council.restore()
	council.tick(.25)
	check(s.crates==3,"No duplicate after restore")
	v.threat=22
	time=v.attack
	council.tick(.25)
	check(v.loyalty==50 and v.stock<15,"No manual partner battle; lost supplies")
	council.aid(0,"security")
	check(v.security==12 and s.metal==12,"Finance local defense")
	s.week=23
	time=530
	council.tick(.25)
	check(s.rivals[0].partners==1 and v.partner,"Rival earns a different partnership")
	s.orders=1
	council.tick(1)
	check(council.c.goal==1,"First sale unlocks next prospect")
	time+=1.
	council.c.village_event=0.
	council.tick(.25)
	check(council.c.village_event>47 and council.c.village_event<=48,"Scout opportunity every two weeks")
	council.c.convoy=time+24
	council.c.cart_source=-1
	council.c.cart_size=6
	council.intercept()
	check(mission=="cart" and battle,"Opt-in supply wagon")
	council.result(true)
	council.result(true)
	check(s.ammo==110 and s.metal==24 and s.wood==52,"Freight recovered once")
	leave_site()
	var owned=s.villages.filter(func(item):return item.owner==0)
	check(owned.size()==1 and owned[0].seen and s.rivals[0].cash<10000,"Rival paid to defend a visible district")
	council.visit(s.villages.find(owned[0]))
	check(not mission,"Cannot travel to another firm’s village")
	staffed=false
	council.tick(.25)
	check(not s.villages[1].seen,"Unstaffed scouts cannot discover districts")
	var prior=s.crates
	free_slots=1
	v.stock-=12
	var copy=s.villages.duplicate(true)
	var expected=council.forecast_step(copy,.25,time,free_slots)
	check(expected==1 and v.pending==0 and s.crates==prior,"Forecast bonus leaves actual village and inventory untouched")
	council.tick(.25)
	check(copy[0]==v,"Forecast matches live partner intake and storage")
	check(s.crates==prior+1 and v.pending==2,"Partial delivery holds the rest at the village")
	council.restore()
	free_slots=2
	time+=1.
	council.tick(.25)
	check(s.crates==prior+3 and v.pending==0,"Saved pending bonus clears when storage opens")
	s.vehicles=[{"kind":"train","partner":0,"travel":.5}]
	check(council.collection_route(0)=="Road   0   •   Rail   1","Partner details show the assigned train")
	check(council.collection_route(1).begins_with("No vehicle"),"Other villages do not inherit the route")
	council.c.convoy=time+24
	council.c.cart_source=0
	council.c.cart_size=4
	council.intercept()
	battle=false
	council.result(true)
	leave_site()
	var loyalty=v.loyalty
	council.settle_cargo(true)
	council.settle_cargo(true)
	check(v.loyalty==loyalty+15,"Return stolen cargo once for loyalty")
	v.loyalty=20
	v.attack=time
	v.threat=50
	council.tick(.25)
	check(not v.partner and not v.pledged and s.vehicles[0].partner==-1 and s.vehicles[0].travel==0.,"Withdrawal frees vehicle and resets pledge")
	council.visit(0)
	check(not mission,"Withdrawal cooldown enforced")
	time+=24.
	council.visit(0)
	check(mission=="village","Council reopens after one day")
	leave_site()
	s.rivals[1].staff=0
	s.rivals[1].fleet=0
	s.week=1
	council.rival_bid()
	var lost=s.villages.filter(func(item):return item.retry>time and item.seen)
	check(s.rivals[1].partners==0 and s.rivals[1].cash<10000 and lost.size()==1 and lost[0].owner==-1,"Unprepared rival loses investment and gives council a 24 h regroup")
	council.free()
	print("SUMMARY ",failures," errors")
	quit(failures)
