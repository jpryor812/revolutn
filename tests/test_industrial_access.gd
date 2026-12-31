extends SceneTree
## A council changes access to crops. Rail ownership, cost and lease payments persist separately.
const Councils=preload("res://scripts/town/councils.gd")
const Freight=preload("res://scripts/town/freight.gd")
const Track=preload("res://scripts/town/track.gd")
var errors=0
var m
var g
var t

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func wait_days(n):
	m.day.clock.day+=n
	t.day=m.day.clock.day

func open_vote(v,challenger):
	wait_days(5)
	t.civic.estates[v.site].loyalty=35
	g.refresh()
	check(Councils.offer(g,v,challenger,10),"Voting opens after protection")
	wait_days(3)

func settle(v,challenger):
	check(Councils.settle(g,v) and not Councils.settle(g,v),"Council vote resolves once")
	if challenger==0:
		check(v.owner==-1 and v.tasks.size()==1 and not g.buy_village(v) and not Freight.active(t).has(v.site),"Vote reserves a task without freight rights")
		v.tasks[0].done=true
		check(g.buy_village(v) and v.defense_at==g.now()+60 and v.defenders==8,"Winning a vote still requires the first defense")
		g._fights[g.s.villages.find(v)]=[]
		g._village_fights()
	check(v.owner==challenger,"Council changes hands after defense")

func access():
	var v=g.s.villages[0]
	g.find_village(v,1)
	g.settle_village(v,1)
	Councils.initialize(g,v)
	var key=v.site
	var rival=g.s.firms[1]
	rival.track={key:true}
	var start=t.money
	check(not Track.lease(t,"missing") and not Track.lease(t,key) and t.money==start,"Unknown and undiscovered stations cannot be leased")
	g.find_village(v,0)
	g.refresh()
	check(not Track.lease(t,key) and t.money==start,"Discovery alone confers no access")
	open_vote(v,0)
	settle(v,0)
	check(t.civic.estates[key].get("rail_owner",-1)==1,"Rival retains station ownership after vote")
	check(v.has("picks") and not Track.lease(t,key),"Volunteer choice required before service")
	if v.has("picks"):
		g.pick(v,0)
		g.welcome(v)
	check(Freight.active(t).has(key) and Track.path(t,key).is_empty(),"New partner, no free track")
	t.civic.estates[key].public=false
	check(not Track.lease(t,key),"An active but undisclosed line cannot be leased")
	g.refresh()
	var quote=Track.quote(t,key)
	var price=ceili(float(quote.cost)*.25)
	t.money=price-1
	check(not Track.lease(t,key) and t.money==price-1 and Track.path(t,key).is_empty(),"Insufficient funds do not grant access")
	t.money=50000
	var assets=g.race.finances(0).assets
	var paid=t.money
	var lines=t.ledger.size()
	check(Track.lease(t,key) and not Track.lease(t,key),"One lease per site")
	if not Track.path(t,key): return
	check(t.money==paid-price and t.ledger.size()==lines+1 and t.civic.get("toll_credits",{}).get("1",0)==price,"One rounded quarter-cost payment to original owner")
	check(t.civic.track[key].owner==1 and g.race.finances(0).assets==assets,"A right of way is not a purchased line")
	check(Track.length(t,"",key)==quote.meters,"Leased path retains quoted distance")
	var id=Freight.buy(t,"train")
	check(id!="" and Freight.set_stops(t,id,[key]),"Leased station accepts train schedules")
	m.save_settlement("Rail lease")
	m.load_settlement()
	g=m.company.competition
	t=m.town_world.town
	v=g.s.villages[0]
	check(not Track.lease(t,key) and t.civic.toll_credits["1"]==price and t.civic.track[key].owner==1,"Reload cannot replay the lease or transfer ownership")
	check(Freight.set_stops(t,id,[key]) and is_finite(Freight.cycle(t,Freight.routes(t)[id])),"Rail schedule survives save")
	var rival_turn=preload("res://scripts/town/rivals.gd")
	rival_turn.morning(g.race,t.day,1)
	rival=g.s.firms[1]
	check(t.civic.toll_credits.get("1",0)==price,"Credit waits for close")
	var books=preload("res://scripts/town/rival_ledger.gd")
	var supplies=rival.materials
	books.advance(t,rival,t.day*1440.-1.)
	books.advance(t,rival,t.day*1440.-1.)
	check(not t.civic.toll_credits.has("1") and rival.history[str(t.day)]==rival.income+price-rival.expenses-supplies,"Rival collects exactly one transit credit")
	var cash=rival.cash
	rival_turn.morning(g.race,t.day,1)
	check(rival.cash==cash,"Second morning call cannot replay transit payment")
	var local=g.s.villages[1]
	g.find_village(local,0)
	g.find_village(local,2)
	g.settle_village(local,0)
	Councils.initialize(g,local)
	g.refresh()
	var home=local.site
	var before=g.race.finances(0).assets
	check(not Track.lease(t,home) and Track.build(t,home),"Build an unserved station, no self-lease")
	if not t.civic.track.has(home):return
	var cost=t.civic.track[home].cost
	check(g.race.finances(0).assets==before+cost,"Owned extension counts once")
	t.set_facilities({"warehouse":1})
	var rig=Freight.routes(t)[id]
	t.hire("chencho","farmer")
	check(Freight.set_stops(t,id,[home]) and Freight.assign(t,id,"chencho"),"Train driver starts service on the owned branch")
	open_vote(local,2)
	# The last load left the station just before the vote closed.
	rig.cargo=[{"n":3,"strain":"Gros Michel","batch":"loaded","origin":home,"born":t.trade.now()-10}]
	rig.step=1
	rig.next=t.trade.now()+5
	t.person("chencho").shift=-2000
	check(not Freight.assign(t,id,"") and not t.assign("chencho","idle") and not Freight.retire(t,id),"In-flight driver cannot be released, reassigned or retired")
	settle(local,2)
	t.minute+=6
	Freight.tick(t)
	check(t.crates.filter(func(x):return x.batch=="loaded").size()==3 and not rig.cargo,"Loaded train can return over former partner’s branch")
	check(not Freight.active(t).has(home) and not Track.lease(t,home),"Crops inaccessible after a rival wins")
	check(t.civic.track.has(home) and t.civic.track[home].owner==0 and g.race.finances(0).assets==before+cost,"Council loss keeps the original paid track")

	var challenger=g.s.firms[2]
	rival_turn.initialize(challenger)
	challenger.cash=100000
	challenger.rigs=["train"]
	var balance=t.money
	rival_turn.morning(g.race,t.day,2)
	check(challenger.track.has(home) and t.money==balance+ceili(cost*.25),"Rival pays the player for access to retained track")
	wait_days(1)
	rival_turn.morning(g.race,t.day,2)
	check(t.money==balance+ceili(cost*.25) and t.civic.estates[home].get("rail_owner",-1)==0,"No recurring fee or ownership transfer on rival reuse")

func _initialize(): run.call_deferred()
func run():
	m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/rail_access_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 8: await physics_frame
	m._enter_settlement()
	t=m.town_world.town
	g=m.company.competition
	m.company.s.invited=true
	g.launch()
	t.money=50000
	t.civic.shipping=true
	access()
	if FileAccess.file_exists(m.save_path): DirAccess.remove_absolute(m.save_path)
	print("SUMMARY ",errors," errors")
	quit(errors)
