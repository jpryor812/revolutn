extends RefCounted
## One decision cycle for the five estates. Only the shipping pass and close
## move the books. Combat uses its own elapsed time and never books another day.
const PLAN="Planning"
const LOAD="Shipping"
const HOLD="Defense"
const FREE="After battle"
const RAID="Offensive"
const STEPS=["Settlement","Contracts","Recruitment","Scouts","Final checks","Night"]
var g
var phase=PLAN
var step=0
var elapsed=0.
var target=-1
var ally=-1
var attacked=false
var support=0.
var preview=0.
var retaliation=-1
var captured=false
var charges=0
var recap=""

func setup(game):
	g=game
	var state=g.firms[0].get("turn",{})
	phase=state.get("phase",PLAN)
	step=state.get("step",0)
	ally=state.get("ally",-1)
	attacked=state.get("attacked",false)
	recap=state.get("recap","")
	preview=state.get("preview",0.)
	if phase==FREE:
		for f in g.firms: f.hostile_until=0.
	g.combat.data.raids.clear()
	if not state and g.day==1 and g.minute==360.:
		g.ai.data.next=[0.,2.,4.,6.,8.]

func snapshot():
	g.firms[0].turn={"phase":phase,"step":step,"ally":ally,"attacked":attacked,"recap":recap,"preview":preview}

func busy():
	return phase in [LOAD,HOLD,RAID] or not g.combat.waves.is_empty()

func time():
	return g.now+elapsed

func guide():
	if phase==HOLD: return "Defend the village"
	if phase==LOAD: return "Harvest and dispatch"
	if phase==FREE: return "Loot   •   Y raid or end day"
	if phase==RAID: return "Raid %s   •   Y retreat"%g.firms[target].name
	if step==0 and g.day==1:
		var task=g.suggestion()
		if task[2] or task[1]=="Staff": return task[0]
		return "Browse contracts"
	return ["Review settlement","Browse contracts","Assign staff","Scouts and partnerships","Review supplies","Start night"][step]

func next():
	if phase!=PLAN or step>=5:
		g.open_page("Night")
		return
	if step==0:
		if g.day==1:
			var task=g.suggestion()
			if task[2]:
				g.builder.open(task[1],task[2])
				return
			if task[1]=="Staff":
				g.open_page("Staff")
				return
		else:
			step=1
			g.builder.open()
			return
		step=1
	var page=["","Contracts","Staff","Scouts","Ledger"][step]
	step+=1
	g.open_page(page)

func home():
	var pos=g.land.dock(0)+Vector3.UP*.15
	g.survivor.position=pos
	g.survivor.velocity=Vector3.ZERO
	g.last_safe=pos

func launch():
	if phase!=PLAN or busy() or g.survivor.dead: return false
	g.desk.close()
	if g.builder.active: g.builder.close()
	if g.overlook: g.survey(false)
	if not g.combat.nearby(0): home()
	phase=LOAD
	for co in g.firms:
		for b in co.buildings: b.erase("started_visual")
	g.lighting()
	g.notify("Harvesting and shipping   •   Defense next")
	return true

func _defend():
	# Finish the last production step with the planning crew. Later
	# captures and repairs affect tomorrow, never today's last harvest.
	g.market.data.next=g.now
	g.work(1.)
	phase=HOLD
	g.lighting()
	g.builder.sync()
	for f in g.firms:
		if f.id: g.ai._crew(f)
		g.combat.raid(f.id,-1,false,g.day)
		f.raided=g.day
		if f.id and f.retaliate>0 and retaliation<0:
			retaliation=f.id
			f.retaliate=0.
	g.combat.tick(0.,false)
	g.notify("Night %d   •   Defend your village"%g.day)

func _tick_rivals(dt):
	# Show the rivals spending their actual daily actions. Unused actions
	# run at dispatch. Their budget never increases while the player waits.
	preview=minf(1000.,preview+dt*1.5)
	var at=(g.day-1)*1440.+preview
	for i in range(1,5):
		if g.ai.data.next[i]<=at:
			var f=g.firms[i]
			var prior=f.next_id
			g.ai._manage(f)
			if f.next_id>prior:
				f.buildings.back().started_visual=preview
			g.ai.data.next[i]+=8. if g.day==1 else 45.

func tick(dt):
	if phase==PLAN:
		_tick_rivals(dt)
		return
	if phase==LOAD:
		g.advance(minf(1439.-g.minute,dt*340.),true)
		if g.minute>=1438.9999: _defend()
		return
	elapsed+=dt*1.5
	g.combat.tick(dt*1.5,false)
	if phase==HOLD and not g.combat.waves.has(0):
		if retaliation>=0:
			g.combat.raid(0,retaliation,true,g.day)
			retaliation=-1
		else:
			phase=FREE
			g.notify("Collect supplies   •   Y to raid or end day")
	if phase==RAID:
		if g.survivor.dead or elapsed>=return_at:
			retreat()
		elif ally>=0 and elapsed>=support:
			support=elapsed+5.
			for body in g.combat.crew_hitboxes.get(target,{}).values():
				if body.is_alive() and body.worker.job=="guard":
					var origin=g.land.center(target)+Vector3.UP*9.
					g.combat.Bananas.shot(g.combat,origin,body.aim_point())
					body.take_damage(16.)
					break

var return_at=0.
func ally_problem(i):
	if phase!=PLAN: return "Plan next day"
	if i not in [1,4]: return "Not a neighbor"
	if ally==i: return "Allied"
	if ally>=0: return "One ally at a time"
	if g.firms[i].heat>0: return "Hostile"
	if g.firms[0].cash<100: return "Need $100"
	return ""

func pact(i):
	if ally_problem(i): return false
	g.pay(g.firms[0],100,"Alliance with "+g.firms[i].name)
	g.credit(g.firms[i],100,"Alliance")
	ally=i
	return true

func trade(buy):
	if phase!=PLAN or ally<0: return false
	var seller=g.firms[ally if buy else 0]
	var buyer=g.firms[0 if buy else ally]
	var free=g.economy.capacity(buyer)-buyer.crates-buyer.dock_crates
	var price=60 if buy else 40
	if free<10 or g.economy.surplus(seller)<10 or buyer.cash<price: return false
	g.pay(buyer,price,"Crates from "+seller.name)
	g.credit(seller,price,"Crates to "+buyer.name)
	g.economy.consume(seller,10,buyer)
	return true

func can_reach(i):
	return i in [1,4] or (ally>0 and abs(i-ally)==1)

func attack(i):
	if phase!=FREE or attacked or i<=0 or i>=5 or i==ally or not can_reach(i) or g.survivor.dead: return false
	g.desk.close()
	target=i
	attacked=true
	phase=RAID
	charges=1
	captured=false
	return_at=elapsed+150.
	g.survivor.position=g.land.dock(i)+Vector3.UP*.2
	g.last_safe=g.survivor.position
	g.survivor.velocity=Vector3.ZERO
	g.combat.provoke(g.firms[i])
	g.notify("E at the dock or warehouse   •   Y to return")
	return true

func retreat():
	if phase!=RAID: return
	g.desk.close()
	g.firms[target].hostile_until=0.
	target=-1
	phase=FREE
	if not g.survivor.dead: home()
	g.notify("Back at your pier   •   Y to end day")

func end_day():
	if phase!=FREE or g.survivor.dead or g.combat.waves.has(0): return false
	# Resolve distant combat with its usual decisions, without forcing
	# the player to wait at a paused desk for the last rival wave.
	while not g.combat.waves.is_empty():
		elapsed+=.35
		g.combat.tick(.35,false)
	g.desk.close()
	var f=g.firms[0]
	var results=g.combat.data.get("outcome","")
	for co in g.firms:
		co.hostile_until=0.
		for w in co.workers+([co.founder_unit] if co.id else []):
			w.down=0.
			w.ready_at=0.
		for b in co.buildings: b.ready_at=0.
	g.combat.next_tick=0.
	g.combat.data.ammo=0.
	for bag in g.combat.bags: bag.node.queue_free()
	g.combat.bags.clear()
	phase=PLAN
	step=0
	preview=0.
	elapsed=0.
	attacked=false
	g.close_books()
	var amounts=f.get("accounts",{}).get(g.day-1,[0,0])
	recap="Day %d   •   %s   •   $%d in, $%d out   •   %d grown   •   %d hauled"%[g.day-1,results,amounts[0],-amounts[1],f.yesterday_grown,f.yesterday_haul]
	g.notify("Day %d   •   L for yesterday’s results"%g.day)
	g.lighting()
	g.changed()
	return true
