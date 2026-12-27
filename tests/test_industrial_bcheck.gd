extends SceneTree
## Equal-value vehicles still need separate daily fees. Intercept a real moving
## load, resume after JSON restore and ensure one rescue produces one delivery.
const Town = preload("res://scripts/town/town.gd")
const F = preload("res://scripts/town/freight.gd")
var failures:=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func _initialize():
	var t=Town.new()
	t.civic.bay="home"
	t.money=200
	var a=F.buy(t,"pack")
	var b=F.buy(t,"pack")
	var fleet=F.routes(t)
	F.Safety.provision(t,fleet[b])
	check(t.civic.transactions.has("escort:%s:1"%b),"Second identical rig pays for its own escort")
	F.Safety.provision(t,fleet[a])
	check(t.money==94 and fleet[a].escort and fleet[b].escort,"Two rigs pay twice")
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	fleet=F.routes(t)
	F.Safety.provision(t,fleet[b])
	F.Safety.provision(t,fleet[b])
	check(t.money==94,"Same-day escort toggle survives reload without more charges")
	t.next_day()
	t.minute=600.
	F.tick(t)
	F.tick(t)
	check(t.money==86,"One day of maintenance and escort per rig")
	t.next_day()
	t.minute=0.
	t.hire("chencho","farmer")
	F.assign(t,a,"chencho")
	var r=fleet[a]
	t.minute=r.next-(t.day-1)*1440.
	F.tick(t)
	check(F.count(r.cargo)==4,"Driver picked up one real load")
	F.Safety.attack(t,r,"bay",t.trade.now(),0.)
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	r=F.routes(t)[a]
	t.minute=r.next-(t.day-1)*1440.
	F.tick(t)
	check(t.count("store")==0 and F.count(r.cargo)==4,"Unresolved ambush prevents unloading")
	var money=t.money
	check(F.Safety.resolve(t,r,"rescue") and not F.Safety.resolve(t,r,"rescue") and t.money==money-15,"One emergency payment")
	t.minute+=2.
	F.tick(t)
	F.tick(t)
	check(t.count("store")==4 and not r.cargo,"Rescued load delivered once")
	print("B oversight failures ",failures)
	quit(failures)
