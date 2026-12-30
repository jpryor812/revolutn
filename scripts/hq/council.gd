extends Node
const VillageCard=preload("res://scripts/hq/village_council_card.gd")
const CartLoot=preload("res://scripts/hq/cart_loot.gd")
const Surprises=preload("res://scripts/hq/surprises.gd")
const Perks=preload("res://scripts/hq/specialist_perks.gd")
const Founder=preload("res://scripts/town/founder.gd")
## A village is contacted by scouts, funded once, then allied only by a win.
## Keep stable indices across save/load because the fleet uses them as routes.
const EstateTime=preload("res://scripts/hq/estate_time.gd")
const DISTRICTS={
	"fish":["Fishing",36,"+4 food and 3 extra crates per 12 collected","A trawler caught the General’s customs men cutting our nets. We want the pier back."],
	"farm":["Agricultural",96,"96 crates per week","The army is taking the whole harvest. Help us keep the next one."],
	"mine":["Mining",32,"4 metal per 12 collected","Our ore carts never make it past the checkpoint. Help us open the road."],
	"timber":["Logging",40,"12 wood per 12 collected","They took our saws and are cutting the valley bare. We can rebuild together."],
	"military":["Mountain",28,"4 h attack warning (6 h with radio) and 30 ammunition per 12 collected","Our sentries are outnumbered. Stand with us and we will share our ammunition."],
	"stone":["Quarry",40,"8 stone per 12 collected","The army wants the stone for its prison. We want it for homes. Help us hold the quarry."],
	"industrial":["Industrial",32,"5% off equipment","The garrison shut down our machine shop. Hold the bridge while we restart the presses."],
	"commercial":["Commercial",36,"Twice the local customers","The General blocked our market road. Help the merchants get back to the square."]}
const Guards=preload("res://scripts/hq/guard_orders.gd")
# Name, historical district (unused), scout milestone, threshold, route metres, material, quantity, investment, map cell.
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

# Keep chart coordinates, milestones and route IDs stable. Roll only the
# district and starting population once, with no dependence on global RNG.
func district_deck(rng):
	var deck=DISTRICTS.keys()
	var extra=deck+deck
	while deck.size()<SITES.size():
		deck.append(extra.pop_at(rng.randi_range(0,extra.size()-1)))
	for i in range(deck.size()-1,0,-1):
		var j=rng.randi_range(0,i)
		var first=deck[i]
		deck[i]=deck[j]
		deck[j]=first
	return deck

func restore():
	choosing=-1
	var rng=RandomNumberGenerator.new()
	rng.seed=int(g.s.seed)+7109
	var deck=district_deck(rng)
	if not g.s.has("council"):
		g.s.council={"selected":-1,"search":0.,"goal":-1,"convoy":-1.,"cart_size":0}
		for site in SITES:
			villages.append({"name":site[0],"kind":deck.pop_back(),"distance":site[4],"seen":false,"partner":false,"pledged":false,
				"stock":0,"capacity":120,"produced":0.,"prior":0,"collected":0,"loyalty":0,"security":0,
				"threat":0,"warned":false,"attack":0.,"retry":0.,"last":""})
	c=g.s.council
	c.merge({"next_bid":504.,"bidder":0,"contacts":int(villages.any(func(v):return v.seen)),
		"leads":0,"specialist_progress":0.,"village_event":72.,"specialist_event":96.,
		"report":0,"cart_source":-1,"cart_cash":0,"recovery":-1,"recovered":0})
	normalize_scouts()
	for v in villages:
		v.merge({"owner":-1,"survey":0.,"pending":0,"release":0.,
			"population":rng.randi_range(15,50),"growth":0.,"migrants":0,
			"offered":v.partner,"resettled":0})
		if not v.has("founding_population"):v.founding_population=v.population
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

func normalize_scouts():
	var free=["village","specialist"]
	for worker in g.s.get("people",[]):
		if worker.role!="scout":continue
		if free.is_empty():
			worker.role="idle"
			worker.level=1
			continue
		if worker.get("scout_focus","") not in free:worker.scout_focus=free[0]
		free.erase(worker.scout_focus)

func survey_hours(focus,level):
	var first=c.leads==0 if focus=="specialist" else c.contacts==0
	if first:return 72.
	var duration=288.-12.*(clampi(level,1,10)-1)
	if focus=="village":
		if g.sites("embassy"):duration/=1.5
		if Founder.owned(g.s,35):duration/=1.25
	return duration*.8 if Perks.has(g.s,"scout") else duration

func search_time(focus="village"):
	for person in g.workers("scout"):
		if person.get("scout_focus","village")==focus:return survey_hours(focus,person.level)
	return INF

func tick(hours):
	if c.goal<0:retarget()
	var time=search_time()
	if is_finite(time):
		c.village_event-=hours
		if c.goal>=0:
			c.search=minf(1.,c.search+hours/time)
			villages[int(c.goal)].survey=c.search
	var headhunt=search_time("specialist")
	if is_finite(headhunt):
		c.specialist_event-=hours
		c.specialist_progress=minf(1.,c.specialist_progress+hours/headhunt)
	for i in villages.size():
		var v=villages[i]
		if v.partner:maintain(i,v,hours,g.now())
	# Never interrupt an active sortie or battle with a second invitation.
	if g.battle or g.mission!="":return
	if g.now()>=c.next_bid:rival_bid()
	if c.convoy>=0 and c.convoy<=g.now():
		c.convoy=-1.
		g.note("The government wagon has passed.")
	if c.search>=.9999999 and c.goal>=0:
		discover(int(c.goal),false)
		return
	if c.specialist_progress>=.9999999:
		c.specialist_progress=0.
		c.leads+=1
		g.race.open_contest()
		return
	if c.village_event<=0 and is_finite(time):report("village")
	elif c.specialist_event<=0 and is_finite(headhunt):report("specialist")

func report(focus):
	if not Surprises.available(g,"scout"):return
	var rng=RandomNumberGenerator.new()
	rng.seed=int(g.s.seed)+int(c.report)*137
	var key=focus+"_event"
	c[key]=48.
	c.report+=1
	var who=focus.capitalize()+" scout"
	var roll=rng.randi_range(0,3)
	if g.now()<c.get("next_cart",120.) or c.convoy>=0 or c.recovery>=0:
		if roll>=2:
			# Small finds settle directly and appear in the weekly report.
			var goods="wood" if roll==2 else "stone"
			var n=10 if roll==2 else 5
			g.reward(goods,n)
			g.s.scout_find=who+" brought back %d %s"%[n,goods]
			g.note(g.s.scout_find)
			return
		if not Surprises.claim(g,"scout"):return
		if roll==0:
			g.note(who+" found a displaced worker.")
			g.pause_event("A new passenger","A worker at the crossing needs a home and a job. Invite them to interview at the dock?",[["Arrange passage",g.race.arrive],["Decline",Callable()]])
		else:
			g.note(who+" found an abandoned crew wagon.")
			g.pause_event("Abandoned crew wagon","The axle broke on the jungle road. There’s room to carry one bundle back.",[
				["40 wood",g.reward.bind("wood",40)],["20 stone",g.reward.bind("stone",20)],["10 metal",g.reward.bind("metal",10)]])
		return
	if not Surprises.claim(g,"convoy"):return
	var allies=villages.filter(func(v):return v.partner)
	c.cart_source=villages.find(allies[rng.randi_range(0,allies.size()-1)]) if allies and roll<2 else -1
	c.cart_cash=0 if c.cart_source>=0 else rng.randi_range(125,350)
	c.convoy=g.now()+24.
	c.cart_id=c.report
	c.next_cart=g.now()+24.*rng.randi_range(8,12)
	c.cart_size=rng.randi_range(4,8) if rng.randf()<.6 else mini(22,9+int(g.s.week/9.))
	g.note(who+" spotted government freight. Villages • one week to intercept.")
	var options=[["Intercept now",intercept],["Later   •   Villages",Callable()]]
	var patrol=Guards.cart_option(g,c.get("cart_id",c.report),c.cart_size)
	if patrol:options.append(patrol)
	g.pause_event("Government freight",cart_text()+"\n%d guards. Intercept within one week."%c.cart_size,options)

func cart_text():
	var n=36 if Founder.owned(g.s,37) else 24
	if c.cart_source>=0:return "%d crates stolen from %s. Keep the cargo or return it for +15 loyalty."%[n,villages[int(c.cart_source)].name]
	return "%d crates, $%d, wood, metal and ammunition"%[n,c.cart_cash]

func settle_cargo(give_back):
	if c.recovery<0:return
	var v=villages[int(c.recovery)]
	var n=c.recovered
	c.recovery=-1
	c.recovered=0
	if give_back:
		v.loyalty=mini(100,v.loyalty+15)
		g.note("%s received the fruit. Loyalty %d/100."%[v.name,v.loyalty])
	else:
		var accepted=g.reward("crates",n)
		g.note("%d of %d recovered crates fit at home."%[accepted,n])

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
		if (i==c.goal and is_finite(search_time())) or i>4+int(g.s.week/6.):continue
		targets.append(i)
	if not targets:return
	var target=targets[int(g.s.seed+239*c.bidder)%targets.size()]
	var v=villages[target]
	# A rival has to fund and win the same defense. A failed bid leaves
	# the village on our chart as a new lead, without claiming its score.
	v.seen=true
	if target==c.goal:retarget()
	ally.cash-=SITES[target][7]
	var force=2+int(ally.get("staff",12)/3.)+int(ally.get("fleet",1))+int(ally.get("specials",0))+int(g.s.week/5.)
	if force<soldiers(target,ally.partners):
		v.retry=g.now()+24.
		g.note("%s failed at %s. The council regroups next week."%[ally.name,v.name])
		return
	v.owner=firm
	ally.partners+=1
	g.note("%s secured %s."%[ally.name,v.name])

func discover(i,envoy):
	var v=villages[i]
	if v.seen or v.owner>=0:return
	v.seen=true
	c.contacts+=1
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

func partners(kind):
	return villages.filter(func(v):return v.partner and v.kind==kind).size()

func market_demand():
	var demand=float(g.population())
	for v in villages:
		if v.partner:demand+=v.population*(2 if v.kind=="commercial" else 1)
		elif v.seen:demand+=v.population*.5
	return demand

func equipment_cost(price):
	return roundi(price*(1.-.05*partners("industrial")))

func food_bonus():return 4*partners("fish")
func intel_hours():return 4 if partners("military") else 0

# The classic village volunteer list. Save the actual candidates, including
# unconfirmed choices, so reopening the offer never rerolls their skills.
var choosing=-1
const EXTRA_CANDIDATES=2
const VOLUNTEER_LEVELS=[Vector2i(2,3),Vector2i(2,4),Vector2i(2,5),Vector2i(3,6)]
const MATRIARCHS=["Doña Luz","Doña Consuelo","Doña Carmen","Doña Mercedes","Doña Rosa","Doña Isabel"]

func volunteer_levels(i,j,expert):
	var bounds=VOLUNTEER_LEVELS[clampi(int(g.s.get("era",0)),0,3)]
	var primary=bounds.y if expert else bounds.x+posmod(int(g.s.seed)+i+j,bounds.y-bounds.x)
	return [primary,bounds.x]

func invitation_limit(i):
	var v=villages[i]
	if v.offered:return v.migrants
	# Deferring the signature preserves the offer alongside the candidates.
	# Later alliances must not invalidate selections or promise absent workers.
	if v.has("picks"):return maxi(0,v.picks.size()-EXTRA_CANDIDATES)
	return mini(v.population-10,5+villages.filter(func(a):return a.partner).size())

func prepare_picks(i):
	var v=villages[i]
	if not v.has("picks"):
		var places=invitation_limit(i)
		if places<=0:
			v.picks=[]
			return
		var names=["Marta","Elisa","Carlos","Óscar","Alicia","Inés","Héctor","Sofía","Miguel","Raúl","Ana","José","Lola","Lidia","Rosa","Jaime","Diego","Isa","Omar","Clara","Nelson","Lina","Berta","César","Julio","Anaís","Sol","Jean"]
		var jobs=g.ROLES.slice(1)
		v.picks=[]
		for j in mini(v.population,places+EXTRA_CANDIDATES):
			var main=jobs[(i+j)%jobs.size()]
			var second=jobs[(i+j+2+j%4)%jobs.size()]
			var star=j<2 and not v.get("took_expert",false)
			var ranks=volunteer_levels(i,j,star)
			v.picks.append({"name":names[(i+j)%names.size()],"on":false,"star":star,
				"levels":{main:ranks[0],second:ranks[1]}})

func choose_residents(i):
	var v=villages[i]
	if not v.partner or not v.migrants:return
	choosing=i
	inspect_site(i)
	prepare_picks(i)
	g.ui.scroll.scroll_vertical=0
	g.show_page("Villages")

func can_pick(v,p):
	if not v.partner and not v.get("defended",false):return false
	var places=invitation_limit(villages.find(v))
	if not places:return false
	if p.on:return true
	if p.star and (v.get("took_expert",false) or v.picks.any(func(w):return w.star and w.on)):return false
	return v.picks.filter(func(w):return w.on).size()<mini(places,v.population-10)

func toggle_pick(i,p):
	var v=villages[i]
	if v.picks.has(p) and can_pick(v,p):p.on=not p.on

func leave_list():
	choosing=-1
	g.ui.scroll.scroll_vertical=0

func volunteer_list(ui,i):
	var v=villages[i]
	var n=v.picks.filter(func(p):return p.on).size()
	var projected=v.duplicate()
	projected.population-=n
	ui.heading("Choose residents   /   "+v.name)
	ui.row("Partnership share","%d%% of contract revenue"%partner_rate())
	ui.text("Select a name to invite them. Select it again to undo. Other skills start at level 1. "+("Your expert has already moved." if v.get("took_expert",false) else "You may welcome one expert from this village."))
	var beds=g.s.beds-g.population()-n
	ui.row("%d of %d chosen"%[n,v.migrants],"Free beds after move   %d"%beds if beds>=0 else "Short by %d beds after move"%(-beds))
	if beds<0:ui.body.get_child(-1).get_child(-1).add_theme_color_override("font_color",Color("a52f17"))
	ui.row("Village harvest","%d → %d crates/week"%[production(v),production(projected)])
	var rows=[]
	for p in v.picks:
		var jobs=p.levels.keys()
		jobs.sort_custom(func(a,b):return p.levels[a]>p.levels[b])
		rows.append(["","%s L%d"%[jobs[0].capitalize(),p.levels[jobs[0]]],"%s L%d"%[jobs[1].capitalize(),p.levels[jobs[1]]]])
	ui.table(["Resident","Primary","Secondary"],rows)
	var grid=ui.body.get_child(-1)
	for j in v.picks.size():
		var p=v.picks[j]
		var slot=(j+1)*3
		var label=grid.get_child(slot)
		grid.remove_child(label)
		label.queue_free()
		var btn=ui.make_button(grid,("✓ " if p.on else "")+("Expert • " if p.star else "")+p.name,toggle_pick.bind(i,p),not can_pick(v,p),"Choose or remove this resident",true,p.on)
		grid.move_child(btn,slot)
	ui.text("New residents join payroll immediately. Anyone else stays here. You can fill unused places later.")
	ui.primary("Welcome new citizens   •   %d"%n,welcome.bind(i),not n)
	ui.action("Back to Villages",leave_list)

func welcome(i):
	var v=villages[i]
	var picked=v.get("picks",[]).filter(func(p):return p.on)
	var n=picked.size()
	if not v.partner or n<=0 or n>v.migrants or v.population-n<10:return
	if picked.filter(func(p):return p.star).size()>int(not v.get("took_expert",false)):return
	v.population-=n
	v.migrants-=n
	for p in picked:
		if p.star:v.took_expert=true
		v.resettled+=1
		var person=g.add_worker("%s · %s"%[p.name,v.name],"idle",1)
		person.look=preload("res://scripts/town/recruit_portrait.gd").look(p)
		for job in person.skills:person.skills[job]=p.levels.get(job,1)
		v.picks.erase(p)
	leave_list()
	g.town.stats()
	g.land.refresh()
	g.economy.recompute()
	g.note("%d residents joined from %s. Assign their jobs in Hiring."%[n,v.name])
	g.show_page("Hiring")

func partner_rate():return 2 if Founder.owned(g.s,32) else 3

func terms(i):
	var v=villages[i]
	var d=SITES[i]
	return DISTRICTS[v.kind][3]+"\n\n"+("Your contribution is paid." if v.pledged else "One-time contribution   •   $%d and %d %s."%[d[7],d[6],d[5]])+"\n%d soldiers   •   %d%% of every gross contract payment after victory."%[strength(i),partner_rate()]+"\n"+benefit(v)

func production(v):
	var base=DISTRICTS[v.kind][1]
	return roundi(base*v.population/float(maxi(v.population,v.get("founding_population",v.population))))

func benefit(v):
	var perks=DISTRICTS[v.kind]
	return "%d crates/week at their warehouse"%production(v)+("   •   "+perks[2] if v.kind!="farm" else "")

func visit(i):
	if g.battle or g.mission!="":return
	var v=villages[i]
	if v.owner>=0 or not v.seen or v.partner or g.now()<v.retry:return
	c.selected=i
	inspect_site(i)
	g.visit("village")
	if v.get("defended",false):g.combat.site.await_pact()

func can_pay(i):
	var d=SITES[i]
	return villages[i].pledged or (g.s.cash>=d[7] and g.s[d[5]]>=d[6])

func interact():
	if g.mission!="village" or g.battle or c.selected<0:return
	if g.combat.player.position.distance_to(Vector3(0,0,-8))>5.:
		g.note("Follow the road to the matriarch and press E nearby.")
		return
	var i=int(c.selected)
	var v=villages[i]
	var title=MATRIARCHS[i%MATRIARCHS.size()]+"   /   Matriarch of "+v.name
	var choices
	if v.get("defended",false):
		choices=[["Offer %d%% of contract revenue"%partner_rate(),accept_pact.bind(i)],["I’ll come back later",g.leave_site]]
	else:
		choices=[["Stand with us" if v.pledged else "Contribute and defend",defend.bind(i),not can_pay(i)],["Return to headquarters",g.leave_site]]
	if g.get("ui"):VillageCard.present(self,i,choices)
	else:g.pause_event(title,terms(i),choices)

func defend(i):
	if g.battle or g.mission!="village" or c.selected!=i or not can_pay(i):return
	var v=villages[i]
	if v.partner or v.get("defended",false) or v.owner>=0 or g.now()<v.retry:return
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

func cart_result(won,personal=false):
	if c.cart_size<=0:return
	c.cart_size=0
	if won:
		var lots=3 if Founder.owned(g.s,37) else 2
		if c.cart_source>=0:
			c.recovery=c.cart_source
			c.recovered=12*lots
			var village=villages[int(c.recovery)]
			g.earn(14)
			if personal:
				CartLoot.receipt(g,{"crates":c.recovered})
				return
			g.pause_event("Recovered cargo","%s marked these %d crates. Return them to the village or keep what fits in storage?"%[village.name,c.recovered],[
				["Return   •   +15 loyalty",settle_cargo.bind(true)],["Keep the fruit",settle_cargo.bind(false)]])
			return
		g.reward("cash",c.cart_cash)
		g.reward("ammo",90)
		g.earn(14)
		if personal:
			CartLoot.receipt(g,{"wood":10*lots,"metal":6*lots,"crates":12*lots},false,"Already collected   •   +$%d and 90 bananas"%c.cart_cash)
			return
		var n=g.reward("crates",12*lots)
		g.reward("metal",6*lots)
		g.reward("wood",10*lots)
		g.note("Wagon seized   •   +$%d   •   %d/%d crates fit, +%d metal, +%d wood, +90 bananas"%[c.cart_cash,n,12*lots,6*lots,10*lots])

func result(won):
	if g.mission=="cart" and c.cart_size>0 and c.convoy<0:
		cart_result(won)
		return
	if g.mission!="village" or c.selected<0:return
	var i=int(c.selected)
	var v=villages[i]
	if v.partner or not v.pledged or v.owner>=0:return
	if not won:
		c.selected=-1
		v.retry=g.now()+24.
		g.note(v.name+" will regroup for one week. Your pledge stands.")
		return
	v.defended=true
	g.note("Road secured   •   Return to the matriarch and press E to discuss a partnership.")

func accept_pact(i):
	if not sign_pact(i):return
	g.leave_site()
	g.town.stats()
	g.economy.recompute()
	if villages[i].get("picks",[]).any(func(p):return p.on):welcome(i)
	elif villages[i].migrants:choose_residents(i)
	else:g.show_page("Villages")

# Victory reserves a meeting, not a sale share. Leaving the site before
# accepting lets the player visit again without another fight or payment.
func sign_pact(i):
	if g.mission!="village" or g.battle or i!=c.selected or i<0:return false
	var v=villages[i]
	if v.partner or not v.get("defended",false) or v.owner>=0:return false
	c.selected=-1
	v.defended=false
	if not v.offered:
		v.migrants=invitation_limit(i)
		v.offered=true
	v.partner=true
	inspect_site(i)
	v.last=""
	v.warned=false
	v.loyalty=70
	v.security=12 if v.kind=="military" else 6
	v.stock=production(v)
	v.prior=v.stock
	v.attack=g.now()+240.+i*7.
	v.threat=8+i
	g.earn(24)
	g.note(v.name+" joined   •   %d%% of gross contract sales. Assign a vehicle in Operations → Vehicles."%partner_rate())
	return true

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
	v.growth+=hours
	if v.growth>=96.:
		v.growth-=96.
		v.population=mini(50,v.population+1)
	v.produced+=hours*production(v)/24.
	var harvest=floori(v.produced)
	v.produced-=harvest
	v.stock=mini(v.capacity,v.stock+harvest)
	if not v.warned and v.attack-clock<=48.:
		v.warned=true
		if live:g.note("%s expects a raid within two weeks. Review aid in Villages."%v.name)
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
				g.note(v.name+" withdrew. Vehicles reassigned home. Visit again in one week.")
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
	if choosing>=0:
		if villages[choosing].partner and villages[choosing].migrants:
			volunteer_list(ui,choosing)
			return
		choosing=-1
	var speed=search_time()
	var crew=g.workers("scout")
	ui.heading("Scout reports    •    %d / 2 scouts"%crew.size())
	if c.recovery>=0:
		ui.row("Recovered crates",str(c.recovered))
		ui.buttons([["Return   •   +15 loyalty",settle_cargo.bind(true)],["Keep the fruit",settle_cargo.bind(false)]])
	var launch=g.s.get("launch_week",{})
	if launch.get("cart")=="offered":
		ui.action("Intercept supply cart   •   %.1f wk left"%((launch.morning+24-g.now())/24.),g.launch_week.intercept.bind(g))
	if c.convoy>g.now():
		ui.row("Government freight   •   %d guards"%c.cart_size,"%.1f wk to intercept"%((c.convoy-g.now())/24.))
		ui.text(cart_text())
		var options=[["Intercept the wagon",intercept,g.battle]]
		var patrol=Guards.cart_option(g,c.get("cart_id",c.report),c.cart_size)
		if patrol:options.append(patrol)
		ui.buttons(options)
	if not crew:ui.text("Assign a scout in Hiring to start searching.")
	elif not is_finite(speed):ui.text("Village search paused. Select a scout’s name in Hiring to switch focus.")
	elif c.goal>=0:
		ui.row("Village survey   •   "+DISTRICTS[villages[int(c.goal)].kind][0],"%d%%    /    %s left"%[floori(100*c.search),EstateTime.days(speed*(1.-c.search))])
	else:ui.text("All currently qualified districts have been surveyed.")
	var headhunt=search_time("specialist")
	ui.row("Specialist search","%d%%    /    %s left"%[floori(100*c.specialist_progress),EstateTime.days(headhunt*(1.-c.specialist_progress))] if is_finite(headhunt) else "Paused   •   Assign in Hiring")
	ui.text("Each working scout also reports an opportunity roughly every two weeks. Switch assignments in Hiring without losing progress.")
	var n=0
	for i in villages.size():
		if villages[i].partner:n+=1
	ui.heading("Villages    •    %d partners   /   %d%% of gross sales"%[n,n*partner_rate()])
	if inspected>=0 and villages[inspected].seen:
		detail(ui,inspected)
		ui.action("Back to village list",inspect_site.bind(-1))
	else:
		if not villages.any(func(v):return v.seen):ui.text("Your first scout report will reveal a village and its partnership terms.")
	var stats=evidence()
	for i in villages.size():
		var v=villages[i]
		if v.seen:
			if inspected==i:continue
			var status="Council ready"
			if v.partner:
				status="%d / %d crates"%[v.stock,v.capacity]
				if v.warned:status+="   •   Raid in %.1f wk"%(maxf(0.,v.attack-g.now())/24.)
			elif v.owner>=0:status=g.s.rivals[int(v.owner)].name
			elif v.retry>g.now():status="Regrouping    %.1f wk"%((v.retry-g.now())/24.)
			elif v.get("defended",false):status="Victory   •   Meet the matriarch"
			elif v.pledged:status="Pledge paid   •   Defend again"
			ui.buttons([[v.name+"    •    "+DISTRICTS[v.kind][0]+"    •    "+status,inspect_site.bind(i)]])
		else:
			if v.owner>=0:continue
			var d=SITES[i]
			if stats[d[2]]>=d[3]:
				if c.goal!=i:ui.buttons([["Survey "+DISTRICTS[v.kind][0]+" district   •   %d m"%v.distance,choose_goal.bind(i)]])
	ui.heading("Types of villages you could meet")
	var bonuses=[]
	for kind in DISTRICTS:bonuses.append([DISTRICTS[kind][0],DISTRICTS[kind][2]])
	ui.table(["Village type","Partner bonus"],bonuses)
	ui.text("Keep one scout looking for villages. In Hiring, assign a second resident to Scout, click their name to select Specialists, then confirm jobs. The two searches run independently.")


func collection_route(i):
	var road=0
	var rail=0
	for rig in g.s.vehicles:
		if rig.partner!=i:continue
		if rig.kind=="train":rail+=1
		else:road+=1
	if not road and not rail:return "No vehicle assigned   •   Operations → Vehicles"
	return "Road   %d   •   Rail   %d"%[road,rail]

func detail(ui,i):
	var v=villages[i]
	ui.heading(v.name+"    •    "+DISTRICTS[v.kind][0]+"    /    %d m"%v.distance)
	ui.row("Residents",str(v.population))
	if v.owner>=0:
		ui.text("Aligned with "+g.s.rivals[int(v.owner)].name)
		return
	if not v.partner:
		if v.get("defended",false):
			ui.text("The road is safe. Meet the matriarch to offer %d%% of contract revenue in exchange for workers."%partner_rate())
			ui.primary("Return to the matriarch   •   Press E nearby",visit.bind(i),g.battle)
			return
		ui.text(terms(i))
		if not can_pay(i):
			var d=SITES[i]
			ui.row("Still needed","$%d   •   %d %s"%[maxi(0,d[7]-g.s.cash),maxi(0,d[6]-g.s[d[5]]),d[5]])
			ui.action("Buy materials",g.show_page.bind("Market"))
		if v.retry>g.now():ui.text("Regrouping   •   %.1f wk left"%((v.retry-g.now())/24.))
		else:ui.action("Visit council   •   Approach the matriarch and press E",visit.bind(i),g.battle)
		return
	ui.text(benefit(v))
	if v.migrants>0:
		ui.row("Ready to move   •   %d"%v.migrants,"Free beds   %d"%(g.s.beds-g.population()))
		var projected=v.duplicate()
		projected.population-=v.migrants
		ui.row("Local harvest if all move","%d → %d crates/week"%[production(v),production(projected)])
		ui.text("They join your payroll immediately. One new local resident arrives every four weeks, up to 50.")
		ui.buttons([["Choose residents",choose_residents.bind(i)],["Hiring",g.show_page.bind("Hiring")]])
	ui.row("Waiting for pickup","%d / %d crates   •   %d received"%[v.stock,v.capacity,v.collected])
	if v.pending>0:ui.row("Waiting for room at HQ","%d extra crates"%v.pending)
	ui.row("Collection route",collection_route(i))
	ui.row("Loyalty","%d / 100"%v.loyalty+("    •    "+v.last if v.last!="" else ""))
	ui.row("Patrol strength    •    %d"%(v.security+int(v.loyalty/20)),"Raid strength %d in %.1f wk"%[v.threat,(v.attack-g.now())/24.] if v.warned else "No recent sighting")
	ui.text("The village handles its own defense. Each loss costs 20 loyalty. At zero, the village withdraws.")
	ui.buttons([["Patrol +6   $350, 5 metal",aid.bind(i,"security"),g.s.cash<350 or g.s.metal<5],["Loyalty +15   $250",aid.bind(i,"loyalty"),g.s.cash<250 or v.loyalty>=100],["Storage +120   $450",aid.bind(i,"capacity"),g.s.cash<450]])
