extends RefCounted
## Off-screen work uses the same minutes, skill levels and building receipts as town.
const Economy=preload("res://scripts/town/company_rules.gd")
const Catalog=preload("res://scripts/build/piece_catalog.gd")
const Rules=preload("res://scripts/town/recruiting.gd")
const Lab=preload("res://scripts/town/lab_tree.gd")

static func payroll(f):
	var total=0
	for p in f.roster:
		if p.get("status","active")=="active": total+=Economy.wage(p.level)
	return total

static func sync(f):
	f.people=f.roster.size()
	f.payroll=payroll(f)
	f.boats=f.fleet.size()
	var base=Economy.services(true)
	var a=f.facilities
	f.guards=0
	f.botanists=0
	f.farmers=0
	f.farmer_levels=0
	var picking_levels=0
	var drivers=int(f.get("drivers",0))
	f.driver_level=0
	f.sales_levels=0
	f.defense=Economy.services(true,f.get("driver_grows",false)).defense+3*int(a.get("guard_tower",0))
	for p in f.roster+f.experts:
		if p.get("status","active")!="active": continue
		match p.job:
			"farmer":
				f.farmer_levels+=p.level
				if f.get("home_route",{}) and not f.driver_level:
					f.driver_level=p.level
					continue
				if drivers>0:
					drivers-=1
					continue
				f.farmers+=1
				picking_levels+=p.level
			"guard":
				f.guards+=1
				f.defense+=Economy.guard(int(p.level))
			"botanist": f.botanists+=1
			"shipper": f.sales_levels+=p.level
	if f.guards and f.profession_perks.has("guard"): f.defense+=1
	f.happy=base.happy+4*int(a.get("park",0))+5*f.benefits.count("festival")
	f.productivity=Economy.productivity(f.happy-2*residents(f))
	f.room=Economy.storage(a)
	if f.get("driver_grows",false):
		f.cycle=Economy.DAY
		f.limit=f.room
		f.daily_supply=mini(f.room,floori(f.grove*Economy.Farm.YIELDS[f.yield_level]*factor(f)))
		return
	if not f.get("driver_grows",false): f.farmer_levels=picking_levels
	f.cycle=Economy.cycle(f.farmer_levels)
	f.limit=mini(Economy.packing(false),Economy.field_limit(f.farmers,picking_levels,42.))
	f.daily_supply=mini(f.limit,floori(f.grove*Economy.DAY/f.cycle*Economy.Farm.YIELDS[f.yield_level]*factor(f)))

static func factor(f):
	return (Economy.daily_yield(f.farmer_levels) if f.get("driver_grows",false) else 1.)*Economy.crop_factor(f.productivity,f.benefits,f.profession_perks)

# Signing gifts are granted once, never on save restoration or a daily tick.
static func signing_bonus(f,h):
	match h.get("bonus",""):
		"savings": f.cash+=40
		"toolbox":
			f.wood+=15
			f.metal+=15
		"cousin": f.available_residents=int(f.get("available_residents",0))+1
		"repeater","revolver":
			if not f.has("guns"): f.guns=[]
			f.guns.append("hunting_rifle" if h.bonus=="repeater" else "38_revolver")

static func residents(f):
	return f.people+f.specials+int(f.get("available_residents",0))

static func specialists(race,f,i):
	f.experts=[]
	f.shares=0
	f.accountants=0
	f.benefits=race.g.benefits(i)
	for h in race.s.get("heroes",[]):
		if h.owner!=i: continue
		if race.g.promised(h,"share",i): f.shares+=1
		if h.role=="Accountant": f.accountants+=1
		Rules.teach(f,h.role)
		var job=Rules.WANTS[h.role]
		var p=f.expert_progress.get(h.name,{"job":job,"level":int(h.levels[job]),"skills":h.levels.duplicate()})
		p.name=h.name
		f.expert_progress[h.name]=p
		f.experts.append(p)
	f.specials=f.experts.size()
	f.special_pay=race.g.upkeep(i)
	sync(f)

static func work(t,f,minutes):
	if minutes<=0.: return
	var w=t.data().work
	var key=str(int(f.business_day))
	f.sales_hours[key]=float(f.sales_hours.get(key,0.))+minutes*f.sales_levels
	var changed=false
	for p in f.roster+f.experts:
		if p.get("status","active")!="active" or p.job in ["idle","recruiter"]: continue
		if p.job=="botanist" and not f.facilities.has("research_bench"): continue
		if p.job in ["logger","miner"]:
			p.work=float(p.get("work",0.))+minutes
			var cycle=Economy.timber(w,p.job,p.level,f.productivity,f.profession_perks)
			while p.work>=cycle:
				p.work-=cycle
				if p.job=="logger": f.wood+=int(w.lumber_yield)
				else:
					f.stone+=int(w.mine_stone)
					f.metal+=int(w.mine_metal)
		if p.level>=Economy.MAX_LEVEL: continue
		if not p.has("training"): p.training={}
		var completed=float(p.training.get(p.job,0.))+minutes
		while p.level<Economy.MAX_LEVEL and completed>=Economy.TRAINING*p.level:
			completed-=Economy.TRAINING*p.level
			p.level+=1
			p.skills[p.job]=p.level
			changed=true
		p.training[p.job]=completed
	if changed: sync(f)

static func build(t,f,id):
	var plan=Catalog.get_def(id)
	if not plan or (id=="rack" and not f.room): return false
	var supplies=0
	var costs={}
	for material in plan.cost:
		var key="metal" if material=="scrap_metal" else material
		var n=int(plan.cost[material])
		supplies+=maxi(0,n-int(f.get(key,0)))*t.price(material)
		costs[key]=n
	var price=int(plan.get("price",0))
	if f.cash<price+supplies+2*(f.payroll+f.special_pay): return false
	for key in costs: f[key]=maxi(0,int(f.get(key,0))-costs[key])
	f.cash-=price+supplies
	f.materials+=supplies
	f.assets+=price
	f.facilities[id]=1+int(f.facilities.get(id,0))
	f.jobs+=1
	sync(f)
	return true

static func shortage(f):
	var n=residents(f)
	var base=Economy.services(true)
	if base.food+Economy.COOP*f.facilities.get("coop",0)<n: return "coop"
	if base.water+Economy.WELL*f.facilities.get("well_house",0)<n: return "well_house"
	if 4*base.beds+3*f.facilities.get("cottage",0)<n: return "cottage"
	if f.defense<(Economy.security_minimum(n) if f.get("driver_grows",false) else n): return "guard_tower"
	if f.happy<2*n: return "park"
	return ""

static func support(t,f):
	var project=shortage(f)
	while project!="":
		if not build(t,f,project): break
		project=shortage(f)
	if project=="": f.short_minutes=0.

static func retention(f,minutes):
	if shortage(f)=="" and f.cash>=0:
		f.short_minutes=0.
		return
	f.short_minutes+=minutes
	if f.short_minutes>=Economy.DAY:
		f.short_minutes-=Economy.DAY
		if f.get("available_residents",0)>0:
			f.available_residents-=1
		elif f.people>1:
			for j in range(f.roster.size()-1,-1,-1):
				if f.roster[j].get("status","active")=="active":
					f.roster.remove_at(j)
					break
		sync(f)

static func research(f):
	if not f.facilities.has("research_bench") or not f.botanists or f.tree.target=="": return ""
	var bonus=f.benefits.count("lab")
	for p in f.roster+f.experts:
		if p.job=="botanist" and p.get("status","active")=="active": bonus+=p.level-1
	var duration=Lab.duration_days(f.tree.target,bonus,false,f.profession_perks.has("botanist"))
	return Lab.advance(f,float(Lab.VARIETIES[f.tree.target].cost)/duration)
