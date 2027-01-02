extends SceneTree
## Five synchronized decision makers, one clock, no resources granted.
## See tests/shores_trials/README.md for baseline, policy and raid runs.
const Ports="res://tests/shores_trials/"
var g
var days=5
var baseline=false
var live=false
var errors=0
var controllers={}
var totals=[]
var leader=-1
var swaps=0
var last_day=0
var audited=-1

# Use the actual game clock, market and AI, with the title and lighting omitted.
class Trial extends "res://scripts/island/game.gd":
	var observations=[]
	func lighting(): pass
	func open_page(_page): pass
	func record(f,amount,reason):
		super.record(f,amount,reason)
		if reason.begins_with("Repair "):
			observations[f.id].repairs-=amount

class Peace:
	var waves={}
	func tick(_dt): pass

class Management extends "res://scripts/island/ai.gd":
	var policies={}
	func tick(dt):
		if g.now>=data.next[0]:
			data.next[0]=g.now+(8. if g.day==1 else 45.)
			policies[0].before(g,g.firms[0])
		super.tick(dt)
	func _manage(f):
		var policy=policies.get(f.id)
		if policy and policy.has_method("before") and policy.before(g,f): return
		super._manage(f)

class Trade extends "res://scripts/island/market.gd":
	func tick(dt):
		if (g.now>=data.next or g.minute>=1439.999) and int(g.minute)%10<2:
			_compete(g.firms[0])
		super.tick(dt)
	func _compete(f):
		var policy=g.ai.policies.get(f.id)
		if policy and policy.has_method("compete") and policy.compete(g,f): return
		super._compete(f)

func _initialize():
	run.call_deferred()

func check(ok,reason):
	if ok: return
	print("FAIL ",reason)
	errors+=1

func setup():
	var key=int(OS.get_environment("SHORES_SEED")) if OS.has_environment("SHORES_SEED") else 798
	seed(key)
	baseline=OS.get_environment("SHORES_BASELINE")=="1"
	live=OS.get_environment("SHORES_LIVE")=="1"
	if OS.has_environment("SHORES_DAYS"): days=maxi(1,int(OS.get_environment("SHORES_DAYS")))
	elif live: days=1
	print("SHORES seed=",key," days=",days," live=",live," baseline=",baseline)
	g=Trial.new()
	g.observations=totals
	g.preview_names=Array(g.names)
	g.land=g.module("land")
	g.economy=g.module("economy")
	g.outreach=g.module("outreach")
	g.ai=Management.new()
	g.ai.setup(g)
	g.ai.policies=controllers
	g.market=Trade.new()
	g.market.setup(g)
	g.combat=Peace.new()
	for i in 5:
		var f=g.make_firm(i)
		g.firms.append(f)
		g.economy.prepare(f)
		g.outreach.prepare(f)
		g.market.prepare(f)
		var path=Ports+"port_%d.gd"%i
		if (not i or not baseline) and FileAccess.file_exists(path):
			controllers[i]=load(path).new()
		check(controllers.has(i) or (baseline and i>0),"Controller missing for "+f.name)
		print("CONTROL ",i," ",f.name," ",path.get_file() if controllers.has(i) else "stock")
		check(f.cash==2500 and f.workers.size()==2 and f.buildings.is_empty() and f.ships.size()==1,"Unequal start at "+f.name)
		totals.append({"low":2500,"missed":0,"late":0,"needs":0,"tight":0,"last":2500,
			"sailed":-1,"paid":-1,"delay":0,"no_ship":0,"sold":0,"last_paid":0,
			"houses":{},"raids":0,"nights":0,"held":0,"lost":0,"repairs":0})

func inspect_houses(f,t):
	for b in f.buildings:
		if b.key!="cottage": continue
		var previous=t.houses.get(b.id,-1)
		if previous==b.parts: continue
		var added=b.parts^previous
		check((previous==-1 and b.parts==0) or (added in g.land.HOUSE_PARTS and b.parts>previous),
			"Skipped a construction step at "+f.name)
		t.houses[b.id]=b.parts
		if b.parts==31:
			print("HOME port=",f.id," day=",g.day," minute=",int(g.minute)," cost=",g.land.invested(b))

func summary():
	var ranks=g.firms.duplicate()
	ranks.sort_custom(func(a,b):return g.value(a)>g.value(b))
	var top=ranks[0]
	var gap=g.value(top)-g.value(ranks[1])
	if gap:
		if leader>=0 and leader!=top.id: swaps+=1
		leader=top.id
	print("DAY ",last_day," lead=",top.name," gap=",gap," changes=",swaps)
	for f in g.firms:
		var t=totals[f.id]
		var ledger=f.get("accounts",{}).get(last_day,[0,0])
		var prefix="D%d %s "%[last_day,f.name]
		check(f.cash==t.last+ledger[0]+ledger[1],prefix+"daily cash movement")
		check(f.cash==2500+f.stats.earned-f.stats.spent,prefix+"cumulative cash reconciliation")
		check(f.crates>=0 and f.dock_crates>=0 and f.cart_load>=0 and f.cart_load<=f.crates,prefix+"inventory")
		t.last=f.cash
		if f.shortage: t.needs+=1
		if f.back_pay: t.late+=1
		if f.cash<3*g.economy.wages(f): t.tight+=1
		if f.stats.paid_orders and t.paid<0: t.paid=last_day
		if f.ships.all(func(s):return s.back>g.now): t.no_ship+=1
		for o in f.history:
			if o.state=="missed" and o.sail==last_day: t.missed+=1
			if o.state=="paid" and o.due==last_day and o.delay: t.delay+=1
		var policy=controllers.get(f.id)
		if policy and policy.has_method("observe"): policy.observe(g,f)
		print("PORT ",f.id," value=",g.value(f)," cash=",f.cash," change=",ledger[0]+ledger[1],
			" crew=",f.workers.size()," homes=",g.count(f,"cottage")," trees=",g.count(f,"dirt")," grown=",f.yesterday_grown,
			" hauled=",f.yesterday_haul," pier=",f.dock_crates," shipped=",f.stats.shipped-t.sold,
			" hulls=",f.ships.size()," paid=",f.stats.paid_orders-t.last_paid," needs=",f.shortage)
		t.sold=f.stats.shipped
		t.last_paid=f.stats.paid_orders

func finish():
	for f in g.firms:
		var t=totals[f.id]
		print("RESULT ",f.name," value=",g.value(f)," cash=",f.cash," low=",t.low," earned=",f.stats.earned,
			" spent=",f.stats.spent," shipped=",f.stats.shipped," firstSail=",t.sailed," firstPaid=",t.paid,
			" auctions=",f.stats.auctions," paid=",f.stats.paid_orders," missed=",t.missed," delayed=",t.delay,
			" needsDays=",t.needs," unpaidDays=",t.late," tightDays=",t.tight," allAwayDays=",t.no_ship,
			" plots=",f.plots.size()," research=",f.completed.size()," deals=",g.outreach.data.owners.values().count(f.id),
			" raids=",t.raids," nights=",t.nights," held=",t.held," lostCrates=",t.lost," repairs=",t.repairs)
	print("TRIAL leaderChanges=",swaps," winner=",g.winner," FAILURES ",errors)

func advance(dt):
	g.advance(dt)
	for f in g.firms:
		var t=totals[f.id]
		if g.land.revision!=audited: inspect_houses(f,t)
		t.low=mini(f.cash,t.low)
		if t.sailed<0 and f.stats.shipped: t.sailed=ceili(g.now/1440.)
	audited=g.land.revision
	if g.day-1>last_day:
		last_day=g.day-1
		summary()

func run():
	setup()
	if live:
		var physics=load(Ports+"live.gd").new()
		physics.setup(g,root,totals)
		for j in 3: await physics_frame
		# Include the last staggered government landing, after midnight.
		var end=days*1440.+360.
		# A late fifth-night landing may need another 25 game minutes past dawn.
		var limit=end+180.
		while g.now<end-.0001:
			var dt=minf(end-g.now,1.5/Engine.physics_ticks_per_second if g.combat.active else 1.)
			dt=minf(dt,1440.-g.minute)
			advance(dt)
			physics.step(dt)
			if g.combat.active or dt<1.: await physics_frame
			if g.now>=end-.0001 and end<limit and totals.any(func(t):return t.nights<days):
				end+=1.
		for f in g.firms:
			check(f.raided>=days and totals[f.id].nights>=days,"Missing government landing at "+f.name)
		physics.cleanup()
	else:
		while last_day<days: advance(1.)
	finish()
	g.panorama.free()
	g.free()
	quit(errors)
