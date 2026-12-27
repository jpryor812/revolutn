extends SceneTree
const Economy=preload("res://scripts/hq/economy.gd")
var fails=0
class Fixture:
	extends Node3D
	var mission=""
	func show_page(_p):pass
	func ground(p):return Vector3(p.x,0,p.y)
	var s={"buildings":[],"cleared":{},"vehicles":[],"villages":[],"bonus":1.,"cash":8000,"sales":0,"orders":0,"revenue":0,"expenses":0,"varieties":["Gros Michel"],"level":1}
	var land
	var office=0
	var time=6.
	var carry=0.
	var river=false
	var decision=[]
	func pause_event(_title,_body,actions):decision=actions
	func zone(p):return "water" if river and absf(p.x-38.)<3. else "plain"
	func pos(b):return Vector2(b.x,b.z)
	func sites(key):return s.buildings.filter(func(b):return b.kind==key)
	func workers(job):
		var list=[]
		if job=="farmer":
			for i in 3:list.append({"id":i,"skills":{"farmer":2},"level":2})
		return list
	func power(role):return office if role=="salesperson" else workers(role).size()*2
	func pay(n):
		if s.cash<n:return false
		s.cash-=n
		s.expenses+=n
		return true
	func reward(_k,n):
		s.cash+=n
		s.revenue+=n
	func note(_m):pass
	func earn(_n):pass
	func now():return time
	func add(kind,x,z):s.buildings.append({"kind":kind,"x":x,"z":z,"progress":1.,"hp":100.})
	func init():
		land=self
		for i in 4:add("farm",-46,i*10.)
		add("packing",-20,0)
		add("warehouse",-20,28)
		add("dock",-20,72)
		add("stable",23,2)

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok:fails+=1

func run():
	var g=Fixture.new()
	g.init()
	root.add_child(g)
	var sim=Economy.new()
	sim.setup(g)
	var panel=preload("res://scripts/hq/journal.gd").new()
	for control in [panel.body,panel.sidebar,panel.stack,panel.scroll,panel.nav,panel.tabs,panel.header,panel.footer,panel.clock,panel.stats,panel.conditions,panel.banner,panel.alert,panel.pop,panel.dialog]:panel.add_child(control)
	for page in ["Production","Shipping","Market","Fleet"]:sim.panel(panel,page)
	check(panel.body.get_child_count()>30,"Journal builds all four economy pages")
	panel.free()
	sim.frame(.03)
	check(sim.visuals.carts.size()==1 and sim.visuals.ships.size()==1,"Freight models appear at home")
	var old_rate=sim.insights.haul
	for i in 19:g.add("paved",-20,i*4)
	sim.recompute()
	check(sim.insights.haul>old_rate,"Paved road increases physical throughput")
	check(sim.insights.trees==40 and sim.insights.possible==160,"Four starting blocks")
	var before_schedule=JSON.stringify(g.s)
	sim.inspect(sim.e.offers[0])
	check(sim.preview.landed==50 and before_schedule==JSON.stringify(g.s),"Contract preview leaves inventory, orders and fleet untouched")
	sim.sign(sim.e.offers[0].id)
	var before=JSON.stringify(g.s)
	var forecast=sim.project()
	check(JSON.stringify(g.s)==before,"Forecast leaves the live economy untouched")
	for i in 71:
		g.time+=.25
		sim.tick(.25)
	check(sim.e.today==forecast[0],"Actual harvest and sailing equal tonight’s forecast")
	check(sim.e.shipped==50 and g.s.sales==0,"Continuous sailing before sale")
	g.s=JSON.parse_string(JSON.stringify(g.s))
	sim.restore()
	for i in 100:
		g.time+=.25
		sim.tick(.25)
	check(g.s.sales==250 and g.s.orders==1,"Paid once on arrival across a reload")
	check(sim.consume_crates(10000)<=160 and sim.stock(sim.e)==0,"Theft cannot exceed storage")
	g.s.villages.append({"partner":true,"name":"Test","distance":200,"stock":100})
	sim.buy_rig("small")
	sim.route(1,0)
	for i in 16:
		g.time+=.25
		sim.tick(.25)
	check(g.s.villages[0].stock==84 and sim.e.today.received==16,"Staffed partner collection and stock conservation")
	g.s.villages[0].partner=false
	g.s.vehicles[1].travel=.99
	g.time+=.25
	sim.tick(.25)
	check(g.s.villages[0].stock==84 and g.s.vehicles[1].travel==0,"Losing a partnership cancels collection even between route refreshes")
	sim.free()
	g.free()
	g=Fixture.new()
	g.init()
	sim=Economy.new()
	sim.setup(g)
	var big=sim.e.offers.back()
	sim.propose(big)
	check(sim.e.signed.is_empty() and g.decision.size()==2 and sim.preview.landed<big.n,"An overbooked schooner requires confirmation before signing")
	check(g.decision[1][1].is_valid(),"Risk confirmation binds the contract action")
	g.s.level=3
	sim.buy_ship("coaster")
	sim.buy_rig("small")
	sim.propose(big)
	check(sim.e.signed.size()==1 and sim.insights.efficiency==100,"A second cart and steamer can cover the full starting crop")
	var haul=sim.insights.haul
	g.s.buildings[6].z=112
	sim.recompute()
	check(sim.insights.haul<haul,"Distant dock lowers throughput")
	g.river=true
	g.add("farm",60,0)
	sim.recompute()
	check(sim.insights.trees==50 and sim.insights.reachable==40 and sim.insights.efficiency<=80,"Isolated blocks cannot feed the packing house")
	for x in range(30,47,4):g.add("bridge",x,0)
	sim.recompute()
	check(sim.insights.reachable==50,"Bridge restores cross-river harvest")
	sim.e.reserve=160
	sim.recompute()
	check(sim.insights.efficiency==0 and "reserve" in sim.insights.hint,"A full reserve identifies the blocking stage")
	g.s.buildings[5].hp=0
	var money=g.s.cash
	sim.supply("crates",10)
	check(g.s.cash==money and sim.stock(sim.e)==0,"No payment for supplies that cannot fit after warehouse damage")
	sim.free()
	g.free()
	g=Fixture.new()
	g.init()
	sim=Economy.new()
	sim.setup(g)
	for day in 52*7:
		if day==10:
			g.s.level=3
			sim.buy_ship("coaster")
			sim.buy_rig("large")
		if day==25:
			g.office=9
			sim.buy_ship("coaster")
		if day==50:
			g.s.level=5
			g.add("shipyard",40,70)
			sim.recompute()
			sim.buy_ship("freighter")
		if day==20:
			for i in 5:g.add("farm",-56,i*6)
			g.add("packing",-20,11)
		for o in sim.e.offers.duplicate():
			if o.n<=360:sim.sign(o.id)
		for j in 96:
			g.time+=.25
			sim.tick(.25)
		g.pay(48+g.office*2)
		if day in [6,20,51,181,363]:print("SIM day ",day+1," cash ",g.s.cash," orders ",g.s.orders," shipped ",sim.e.shipped," sales ",g.s.sales)
	check(g.s.cash>500000 and g.s.orders>150,"52 week simulation grows")
	g.free()
	sim.free()
	print("SUMMARY ",fails," errors")
	quit(fails)
func _initialize():run.call_deferred()
