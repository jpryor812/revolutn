extends RefCounted
## A job's grade is still read by Town. Only the unfinished instruction time
## lives here, indexed separately for each person and craft.
const STEP_MINUTES := preload("res://scripts/town/company_rules.gd").TRAINING

static func speed(t) -> float:
	return (1.5 if t.facility("school") or t.civic.get("school",false) else 1.) * (1.25 if t.learned(23) else 1.)

static func remaining(t,p,job:String) -> float:
	var key:String=p.id+t.craft_of(job)
	var level:int=t.own_level(p,job)
	if level>=t.MAX_LEVEL:return 0.
	return maxf(0.,STEP_MINUTES*level-float(t.civic.get("training",{}).get(key,0.)))/speed(t)

static func active(t) -> Array:
	var workers:=[]
	var radios:int=t.civic.get("radios",0)
	for p in t.people:
		if not p.hired or p.has("away") or p.job=="idle" or p.state=="bonked" or p.arrives>t.day: continue
		if p.state=="driving" and (p.job in t.Shops.LIST or p.job in ["botanist","recruiter"]):continue
		if p.job=="botanist" and not t.facility("research_bench"): continue
		if p.job=="recruiter":
			if radios<=0: continue
			radios-=1
		if t.Shops.LIST.has(p.job) and not t.civic.get("shops",{}).has(p.job):continue
		workers.append(p)
	return workers

static func advance(t,minutes:float) -> void:
	if minutes<=0. or not t.civic.get("charter",false): return
	if not t.civic.has("training"): t.civic.training={}
	var elapsed:=minutes*speed(t)
	for p in active(t):
		var job:String=t.craft_of(p.job)
		var key:String=p.id+job
		var level:int=t.own_level(p,job)
		if level>=t.MAX_LEVEL:continue
		var value:=float(t.civic.training.get(key,0.))+elapsed
		while level<t.MAX_LEVEL and value+.000001>=STEP_MINUTES*level:
			value=maxf(0.,value-STEP_MINUTES*level)
			t.civic.xp[key]=int(t.civic.xp.get(key,0))+16
			var next:int=t.own_level(p,job)
			if next<=level:break
			level=next
			t.person_changed.emit(p.id)
			t.happened.emit("trained",{"id":p.id,"name":p.name,"job":job,"level":level})
		t.civic.training[key]=value
