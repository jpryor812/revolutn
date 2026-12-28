extends Node
const Founder=preload("res://scripts/town/founder.gd")
## A village is contacted by scouts, funded once, then allied only by a win.
## Keep stable indices across save/load because the fleet uses them as routes.
const Chart=preload("res://scripts/hq/council_map.gd")
const DISTRICTS={
	"fish":["Fishing",36,"3 extra crates per 12 collected","A trawler caught the General’s customs men cutting our nets. We want the pier back."],
	"farm":["Growing",96,"96 crates per day","The army is taking the whole harvest. Help us keep the next one."],
	"mine":["Mining",32,"4 metal per 12 collected","Our ore carts never make it past the checkpoint. Help us open the road."],
	"timber":["Forestry",40,"12 wood per 12 collected","They took our saws and are cutting the valley bare. We can rebuild together."],
	"military":["Frontier",28,"30 ammunition per 12 collected","Our sentries are outnumbered. Stand with us and we will share our ammunition."],
	"stone":["Quarry",40,"8 stone per 12 collected","The army wants the stone for its prison. We want it for homes. Help us hold the quarry."]}
# Name, district, scout milestone, threshold, route metres, material, quantity, investment, map cell.
const SITES=[
	["Bahía Bonita","fish","Orders",0,160,"wood",8,220,0,2],
	["Caña Clara","farm","Orders",1,290,"wood",12,400,1,1],
	["Piedra Roja","mine","Buildings",3,410,"stone",8,450,0,0],
	["Los Cedros","timber","Citizens",14,520,"metal",10,520,3,1],
	["La Guarnición","military","Raids",2,560,"wood",28,640,4,1],
	["Las Brisas","farm","Crates picked",900,630,"metal",15,850,2,2],
	["Santa Elena","stone","Orders",8,720,"wood",24,1000,3,0],
	["Puerto Miel","fish","Happiness",65,790,"stone",18,1250,4,2],
	["San Plátano","farm","Citizens",22,860,"metal",22,1550,1,2],
	["El Socavón","mine","Buildings",18,1020,"stone",36,1800,1,0],
	["El Mirador","military","Raids",8,1080,"metal",32,2400,2,0],
	["Monteverde","timber","Orders",24,1150,"stone",50,2600,4,0],
	["La Esperanza","farm","Crates picked",8000,1300,"wood",75,3400,0,1],
	["Los Robles","stone","Citizens",34,1480,"wood",65,3900,3,2],
	["La Palma","farm","Orders",12,740,"metal",24,1400,0,3],
	["Cerro Azul","mine","Crates picked",4200,1110,"wood",54,2000,1,3],
	["Río Claro","fish","Happiness",55,835,"stone",24,830,2,3],
	["Camarón","timber","Raids",5,920,"metal",16,1100,3,3],
	["Loma Alta","military","Buildings",9,680,"stone",25,800,4,3],
	["Flor de Mayo","farm","Orders",40,1590,"wood",80,4000,0,4],
	["Dos Ríos","stone","Happiness",75,1230,"metal",18,2600,4,4]]
const BONUS={"fish":["crates",3],"mine":["metal",4],"stone":["stone",8],"timber":["wood",12],"military":["ammo",30]}
var g
var c:Dictionary
var inspected=-1
var villages:
	get:return g.s.villages

func setup(game):
	g=game
	restore()

func restore():
	if not g.s.has("council"):
		g.s.council={"selected":-1,"search":0.,"goal":-1,"convoy":-1.,"next_cart":74.,"next_envoy":144.,"cart_size":0}
		for site in SITES:
			villages.append({"name":site[0],"kind":site[1],"distance":site[4],"seen":false,"partner":false,"pledged":false,
				"stock":0,"capacity":120,"produced":0.,"prior":0,"collected":0,"loyalty":0,"security":0,
				"threat":0,"warned":false,"attack":0.,"retry":0.,"last":""})
	c=g.s.council
	c.merge({"next_bid":504.,"bidder":0})
	for v in villages:
		v.merge({"owner":-1,"survey":0.,"pending":0,"release":0.})
		if v.owner>=0:v.seen=true
	inspected=-1
	retarget()

func evidence():
	return {"Orders":g.s.orders,"Raids":g.s.wins,"Buildings":g.s.built,"Citizens":g.population(),
		"Crates picked":g.s.get("econ",{}).get("picked",0),"Happiness":g.s.happy}

func eligible():
	var list=[]
	var stats=evidence()
	for i in villages.size():
		var site=SITES[i]
		if not villages[i].seen and villages[i].owner<0 and stats[site[2]]>=site[3]:list.append(i)
	return list

func retarget():
	var options=eligible()
	if not options.has(int(c.goal)):
		c.goal=options.front() if options else -1
		c.search=villages[int(c.goal)].survey if c.goal>=0 else 0.

func search_time():
	if not g.sites("scout") or not g.power("scout"):return INF
	var speed=(1.+g.power("scout"))*(1.5 if g.sites("embassy") else 1.)
	if Founder.owned(g.s,35):speed*=1.25
	return (36. if c.goal==0 else 144.)/speed

func tick(hours):
	if c.goal<0:retarget()
	var time=search_time()
	if c.goal>=0 and is_finite(time):
		c.search=minf(1.,c.search+hours/time)
		villages[int(c.goal)].survey=c.search
	for i in villages.size():
		var v=villages[i]
		if v.partner:maintain(i,v,hours,g.now())
	# Never interrupt an active sortie or battle with a second invitation.
	if g.battle or g.mission!="":return
	if g.now()>=c.next_bid:rival_bid()
	if c.convoy>=0 and c.convoy<=g.now():
		c.convoy=-1.
		g.note("The government wagon has passed.")
	if c.search>=1. and c.goal>=0:
		discover(int(c.goal),false)
		return
	if g.now()>=c.next_envoy:
		c.next_envoy=g.now()+336.
		var options=eligible()
		options.erase(0)
		if is_finite(time):options.erase(int(c.goal))
		if options:
			discover(options.back(),true)
			return
	if g.now()>=c.next_cart and is_finite(time):
		c.next_cart=g.now()+336.+int(g.s.seed+g.s.week*37)%145
		c.convoy=g.now()+24.
		c.cart_size=mini(22,5+int(g.s.week/2.))
		g.note("Scouts spotted government freight. Villages • 24 h to intercept.")

func rival_bid():
	# Stagger three firms. The two nearest villages stay available to the player.
	var firm=int(c.bidder)%3
	c.bidder+=1
	c.next_bid+=168.+int(g.s.seed+c.bidder*107)%110
	var ally=g.s.rivals[firm]
	if ally.partners>=4:return
	var targets=[]
	for i in range(2,villages.size()):
		var v=villages[i]
		if v.partner or v.owner>=0 or v.pledged or g.now()<v.retry or ally.cash<SITES[i][7]:continue
		if (i==c.goal and is_finite(search_time())) or i>4+g.s.week:continue
		targets.append(i)
	if not targets:return
	var target=targets[int(g.s.seed+239*c.bidder)%targets.size()]
	var v=villages[target]
	# A rival has to fund and win the same defense. A failed bid leaves
	# the village on our chart as a new lead, without claiming its score.
	v.seen=true
	if target==c.goal:retarget()
	ally.cash-=SITES[target][7]
	var force=2+int(ally.get("staff",12)/3.)+int(ally.get("fleet",1))+int(ally.get("specials",0))+int(g.s.week)
	if force<soldiers(target,ally.partners):
		v.retry=g.now()+24.
		g.note("%s failed at %s. The council regroups in 24 h."%[ally.name,v.name])
		return
	v.owner=firm
	ally.partners+=1
	g.note("%s secured %s."%[ally.name,v.name])

func discover(i,envoy):
	var v=villages[i]
	if v.seen or v.owner>=0:return
	v.seen=true
	if c.goal==i:c.search=0.
	retarget()
	g.earn(6)
	inspect_site(i)
	var title=("Delegation from " if envoy else "Scouts found ")+v.name
	g.note(title)
	g.pause_event(title,terms(i)+"\n\nVisit the council and defend the village to earn a partnership. Take up to three active guards.",[
		["Visit "+v.name,visit.bind(i)],["Review terms",g.show_page.bind("Villages")],["Later",Callable()]])

func inspect_site(i):
	inspected=i

func strength(i):
	return soldiers(i,villages.filter(func(v):return v.partner).size())

func soldiers(i,count):
	return 6+mini(i,8)+mini(18,count*2)

func partner_rate():return 2 if Founder.owned(g.s,32) else 3

func terms(i):
	var v=villages[i]
	var d=SITES[i]
	return DISTRICTS[v.kind][3]+"\n\n"+("Your contribution is paid." if v.pledged else "One-time contribution   •   $%d and %d %s."%[d[7],d[6],d[5]])+"\n%d soldiers   •   %d%% of every gross contract payment after victory."%[strength(i),partner_rate()]+"\n"+benefit(v)

func benefit(v):
	var perks=DISTRICTS[v.kind]
	return "%d crates/day at their warehouse"%perks[1]+("   •   "+perks[2] if v.kind!="farm" else "")

func visit(i):
	if g.battle or g.mission!="":return
	var v=villages[i]
	if v.owner>=0 or not v.seen or v.partner or g.now()<v.retry:return
	c.selected=i
	inspect_site(i)
	g.visit("village")

func can_pay(i):
	var d=SITES[i]
	return villages[i].pledged or (g.s.cash>=d[7] and g.s[d[5]]>=d[6])

func interact():
	if g.mission!="village" or g.battle or c.selected<0:return
	if g.combat.player.position.distance_to(Vector3(0,0,-8))>5.:
		g.note("Follow the road to the council chair and press E nearby.")
		return
	var i=int(c.selected)
	var v=villages[i]
	var ready=can_pay(i)
	g.pause_event(v.name+"   /   Council chair",terms(i)+"\n\n"+("The deal is yours if we hold the road." if ready else "Come back with the requested funds and supplies."),[
		["Stand with us" if v.pledged else "Contribute and defend",defend.bind(i),not ready],["Return to headquarters",g.leave_site]])

func defend(i):
	if g.battle or g.mission!="village" or c.selected!=i or not can_pay(i):return
	var v=villages[i]
	if v.partner or v.owner>=0 or g.now()<v.retry:return
	var d=SITES[i]
	if not v.pledged:
		if not g.pay(d[7]):return
		g.s[d[5]]-=d[6]
		v.pledged=true
	g.fight("village",strength(i))

func intercept():
	if g.battle or g.mission!="" or c.convoy<=g.now():return
	c.selected=-1
	c.convoy=-1.
	g.visit("cart")
	if g.mission=="cart" and not g.battle:g.fight("cart",int(c.cart_size))

func result(won):
	if g.mission=="cart" and c.cart_size>0 and c.convoy<0:
		c.cart_size=0
		if won:
			var lots=3 if Founder.owned(g.s,37) else 2
			var n=g.reward("crates",12*lots)
			g.reward("metal",6*lots)
			g.reward("wood",10*lots)
			g.reward("ammo",90)
			g.earn(14)
			g.note("Wagon seized   •   %d/%d crates fit, +%d metal, +%d wood, +90 bananas"%[n,12*lots,6*lots,10*lots])
		return
	if g.mission!="village" or c.selected<0:return
	var i=int(c.selected)
	c.selected=-1
	var v=villages[i]
	if v.partner or not v.pledged or v.owner>=0:return
	if not won:
		v.retry=g.now()+24.
		g.note(v.name+" will regroup for 24 hours. Your pledge stands.")
		return
	v.partner=true
	v.last=""
	v.warned=false
	v.loyalty=70
	v.security=12 if v.kind=="military" else 6
	v.stock=DISTRICTS[v.kind][1]
	v.prior=v.stock
	v.attack=g.now()+240.+i*7.
	v.threat=8+i
	g.earn(24)
	g.note(v.name+" joined   •   %d%% of gross contract sales. Assign a vehicle in Logistics."%partner_rate())

# Projection mutates the forecast copy only. Match live harvests, failed
# defenses and fishing bonuses before each simulated collection.
func forecast_step(copy,hours,clock,available):
	var added=0
	for i in copy.size():
		var v=copy[i]
		if v.partner:added+=maintain(i,v,hours,clock,maxi(0,available-added))
	return added

func maintain(i,v,hours,clock,room=-1):
	var live=room<0
	var added=0
	# Freight removes units after our tick. The difference is real receipts, not capacity.
	var offload=maxi(0,v.prior-v.stock)
	v.collected+=offload
	if BONUS.has(v.kind):
		var perk=BONUS[v.kind]
		var packs=floori(v.collected/12.)-floori((v.collected-offload)/12.)
		v.pending+=packs*perk[1]
		# A full HQ warehouse delays fishing bonuses. Avoid repeated storage
		# lookups on every frame while waiting for the next free slot.
		if v.pending>0 and (packs>0 or clock>=v.release):
			if live:v.pending-=g.reward(perk[0],v.pending)
			elif perk[0]=="crates":
				added=mini(room,v.pending)
				v.pending-=added
			else:v.pending=0
			v.release=clock+1.
	v.produced+=hours*DISTRICTS[v.kind][1]/24.
	var harvest=floori(v.produced)
	v.produced-=harvest
	v.stock=mini(v.capacity,v.stock+harvest)
	if not v.warned and v.attack-clock<=48.:
		v.warned=true
		if live:g.note("%s expects a raid within 48 h. Review aid in Villages."%v.name)
	if clock>=v.attack:
		var defended=v.security+int(v.loyalty/20)>=v.threat
		v.loyalty=clampi(v.loyalty+(5 if defended else -20),0,100)
		if not defended:v.stock=floori(v.stock*.25)
		v.last="Patrol held" if defended else "Raided • lost 75% of stock"
		if live:g.note("%s   •   %s   •   Loyalty %d"%[v.name,v.last,v.loyalty])
		v.attack=clock+336.+i*9
		v.warned=false
		v.threat=mini(45,9+i+int((1+floori(clock/168.))*.6))
		if v.loyalty==0:
			v.partner=false
			v.pledged=false
			v.stock=0
			v.pending=0
			v.retry=clock+24.
			if live:
				for rig in g.s.vehicles:
					if rig.partner==i:
						rig.partner=-1
						rig.travel=0.
				g.note(v.name+" withdrew. Vehicles reassigned home. Visit again in 24 hours.")
	v.prior=v.stock
	return added

func aid(i,choice):
	var v=villages[i]
	if not v.partner:return
	match choice:
		"security":
			if g.s.metal<5 or not g.pay(350):return
			g.s.metal-=5
			v.security+=6
		"loyalty":
			if v.loyalty>=100 or not g.pay(250):return
			v.loyalty=mini(v.loyalty+15,100)
		"capacity":
			if not g.pay(450):return
			v.capacity+=120
	g.note(v.name+" accepted your support.")

func choose_goal(i):
	if eligible().has(i):
		c.goal=i
		c.search=villages[i].survey

func panel(ui,_key):
	var speed=search_time()
	var crew=g.workers("scout")
	ui.heading("Scout reports    •    %d scouts   /   %d combined levels"%[crew.size(),g.power("scout")])
	if c.convoy>g.now():
		ui.row("Government freight   •   %d guards"%c.cart_size,"%.1f h to intercept"%(c.convoy-g.now()))
		ui.action("Intercept    •    %d crates, wood, metal and ammunition"%(36 if Founder.owned(g.s,37) else 24),intercept,g.battle)
	if not g.sites("scout"):ui.text("Build a scouting office in Build → Company. Additional scouts and higher levels shorten searches.")
	elif not crew:ui.text("Assign a scout in Hiring to start searching.")
	elif c.goal>=0:
		ui.row("Survey   •   "+DISTRICTS[villages[int(c.goal)].kind][0],"%d%%    /    %.1f h left"%[floori(100*c.search),speed*(1.-c.search)])
	else:ui.text("All currently qualified districts have been surveyed.")
	ui.buttons([["Construction",g.show_page.bind("Build")],["Hiring",g.show_page.bind("Hiring")],["Logistics",g.show_page.bind("Logistics")]])
	var n=0
	for i in villages.size():
		if villages[i].partner:n+=1
	ui.heading("Island districts    •    %d partners   /   %d%% of gross sales"%[n,n*partner_rate()])
	if ui.get("body")!=null:
		var chart=Chart.new()
		ui.body.add_child(chart)
		chart.setup(self)
		chart.picked.connect(func(index):
			inspect_site(index)
			ui.refresh.call_deferred())
		ui.text("Select a district   •   Green partner   /   Gold council   /   Violet rival   /   Red raid")
	if inspected>=0 and villages[inspected].seen:detail(ui,inspected)
	var stats=evidence()
	var targets=[]
	for i in villages.size():
		var v=villages[i]
		if v.seen:
			if inspected==i:continue
			var status="Council ready"
			if v.partner:
				status="%d / %d crates"%[v.stock,v.capacity]
				if v.warned:status+="   •   Raid in %.1f h"%maxf(0.,v.attack-g.now())
			elif v.owner>=0:status=g.s.rivals[int(v.owner)].name
			elif v.retry>g.now():status="Regrouping    %.1f h"%(v.retry-g.now())
			elif v.pledged:status="Pledge paid   •   Defend again"
			ui.buttons([[v.name+"    •    "+status,inspect_site.bind(i)]])
		else:
			if v.owner>=0:continue
			var d=SITES[i]
			if stats[d[2]]>=d[3]:
				if c.goal!=i:ui.buttons([["Survey "+DISTRICTS[v.kind][0]+" district   •   %d m"%v.distance,choose_goal.bind(i)]])
			else:targets.append([DISTRICTS[v.kind][0],d[2],"%d / %d"%[stats[d[2]],d[3]]])
	if targets:
		ui.heading("Unlock more leads")
		ui.table(["District","Milestone","Progress"],targets)
		ui.text("Qualified villages can also send delegates on their own.")

func detail(ui,i):
	var v=villages[i]
	ui.heading(v.name+"    •    "+DISTRICTS[v.kind][0]+"    /    %d m"%v.distance)
	if v.owner>=0:
		ui.text("Aligned with "+g.s.rivals[int(v.owner)].name)
		return
	if not v.partner:
		ui.text(terms(i))
		if not can_pay(i):
			var d=SITES[i]
			ui.row("Still needed","$%d   •   %d %s"%[maxi(0,d[7]-g.s.cash),maxi(0,d[6]-g.s[d[5]]),d[5]])
			ui.action("Visit Captain Hale’s market",g.show_page.bind("Market"))
		if v.retry>g.now():ui.text("Regrouping   •   %.1f h left"%(v.retry-g.now()))
		else:ui.action("Visit council   •   Approach the chair and press E",visit.bind(i),g.battle)
		return
	ui.text(benefit(v))
	ui.row("Waiting for pickup","%d / %d crates   •   %d received"%[v.stock,v.capacity,v.collected])
	if v.pending>0:ui.row("Waiting for room at HQ","%d extra crates"%v.pending)
	var assigned=g.s.vehicles.filter(func(rig):return rig.partner==i).size()
	ui.row("Collection route","%d vehicles"%assigned if assigned else "No vehicle assigned   •   Logistics")
	ui.row("Loyalty","%d / 100"%v.loyalty+("    •    "+v.last if v.last!="" else ""))
	ui.row("Patrol strength    •    %d"%(v.security+int(v.loyalty/20)),"Raid strength %d in %.1f h"%[v.threat,v.attack-g.now()] if v.warned else "No recent sighting")
	ui.text("The village handles its own defense. Each loss costs 20 loyalty. At zero, the village withdraws.")
	ui.buttons([["Patrol +6   $350, 5 metal",aid.bind(i,"security"),g.s.cash<350 or g.s.metal<5],["Loyalty +15   $250",aid.bind(i,"loyalty"),g.s.cash<250 or v.loyalty>=100],["Storage +120   $450",aid.bind(i,"capacity"),g.s.cash<450]])
