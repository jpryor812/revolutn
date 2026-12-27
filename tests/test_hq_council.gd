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
func workers(_job):return [1] if staffed else []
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
	var v=s.villages.front()
	staffed=false
	council.tick(24)
	check(not v.seen,"No unstaffed office discovery")
	staffed=true
	council.tick(12)
	check(v.seen and council.eligible().is_empty(),"First lead early; gates on later villages")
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
	council.result(true)
	leave_site()
	check(v.partner and v.stock==36 and s.cash==8780,"Win without duplicate investment")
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
	s.week=7
	time=530
	council.tick(.25)
	check(s.rivals[0].partners==1 and v.partner,"Rival earns a different partnership")
	s.orders=1
	council.tick(1)
	check(council.c.goal==1,"First sale unlocks next prospect")
	time=council.c.next_cart
	council.tick(.25)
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
	council.c.next_envoy=time
	council.tick(.25)
	check(s.villages[1].seen,"Delegation can introduce a village without active scouts")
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
	var chart=Council.Chart.new()
	chart.size=Vector2(690,258)
	chart.setup(council)
	check(chart.points.size()==21 and chart.points[0].route=="rail","Chart shows active rail routes")
	check(chart.hit(chart.location(Vector2(0,2)))==0 and chart.hit(chart.location(Vector2(2,1)))==-1,"Chart resolves a known council separately from HQ")
	chart.free()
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
