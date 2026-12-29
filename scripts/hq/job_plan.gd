extends RefCounted
## Unconfirmed edits live only in the journal. Rows are keyed by person id so
## pay, training and the underlying simulation keep using the committed jobs.
const SHOP_NAMES={"shipping":"Shipping","stand":"Bananas","rum":"Rum","restaurant":"Gun stand"}
var edits={}
var message=""

func clear():
	edits.clear()
	message=""

func focus(p):
	if p.role=="scout":return p.get("scout_focus","village")
	if p.role=="salesperson":return p.get("focus","shipping")
	return ""

func apply_row(p,entry):
	if entry[0]!="guard":
		p.erase("watch")
		p.erase("post")
	p.role=entry[0]
	p.level=int(p.skills.get(p.role,1))
	if p.role=="scout":p.scout_focus=entry[1]
	if p.role=="salesperson":p.focus=entry[1]

func projected(p):
	if not edits.has(p.id):return p
	var copy=p.duplicate()
	apply_row(copy,edits[p.id])
	return copy

func people(g):
	return g.s.people.map(projected)

func store(g,p,role,duty):
	var original=g.s.people.filter(func(w):return w.id==p.id).front()
	if role==original.role and duty==focus(original):edits.erase(p.id)
	else:edits[p.id]=[role,duty]

# During the scout lesson only, permit a locked worker to join the
# scout pair. Other jobs and duties remain subject to the 24-hour lock.
func guided_scout(g,p):
	return g.s.get("trade_intro","")=="scout" and not g.s.get("scout_shift_used",false) and p.status=="active" and not p.get("pledged_role","") and g.workers("scout").size()<2

func frozen(g,p):
	return p.status!="active" or g.town.locked(p)

func workers(roster,role):
	return roster.filter(func(p):return p.status=="active" and p.role==role)

func power(crew):
	return crew.reduce(func(total,p):return total+int(p.level),0)

func wages(roster):
	var sum=0
	for p in roster:
		if p.status!="captured":sum+=p.get("salary",2+int(p.level))
	return sum

func shipping(crew):
	return power(crew.filter(func(p):return focus(p)=="shipping"))

func assign(g,p,role):
	message=""
	if role not in g.ROLES or (frozen(g,p) and not (role=="scout" and guided_scout(g,p))):return
	if p.get("pledged_role","") and role!=p.pledged_role:
		message="You promised %s the %s job."%[p.name,p.pledged_role]
		return
	var duty=""
	if role=="scout":
		var scouts=people(g).filter(func(w):return w.role==role)
		if scouts.size()>=2:
			message="Both scout positions are filled. Move a scout to another job first."
			return
		duty="specialist" if scouts.any(func(w):return focus(w)=="village") else "village"
	elif role=="salesperson":duty="shipping"
	store(g,p,role,duty)

func toggle(g,p):
	message=""
	if frozen(g,p) and not (p.role=="scout" and guided_scout(g,p)):return
	var crew=people(g).filter(func(w):return w.role==p.role)
	if p.role=="scout":
		for other in crew:
			if other.id==p.id:continue
			if frozen(g,other) and not guided_scout(g,other):
				message="Wait for %s’s shift to end before swapping searches."%other.name
				return
			store(g,other,p.role,focus(p))
		store(g,p,p.role,"specialist" if focus(p)=="village" else "village")
	elif p.role=="salesperson":
		var options=SHOP_NAMES.keys()
		for i in range(1,options.size()):
			var duty=options[(options.find(focus(p))+i)%options.size()]
			if duty!="shipping" and crew.filter(func(w):return w.id!=p.id and focus(w)==duty).size()>=g.town.count(duty):continue
			store(g,p,p.role,duty)
			return
		message="No free storefront. Build a shop or move its salesperson to shipping."

func commit(g):
	# Validate every edit before applying any. A worker might have left during
	# planning, or a raid could have damaged a building.
	var roster=people(g)
	var changed=[]
	for p in roster:
		if not edits.has(p.id):continue
		if (frozen(g,p) and not (p.role=="scout" and guided_scout(g,p))) or (p.get("pledged_role","") and p.role!=p.pledged_role):
			message="%s is no longer available. Discard changes and try again."%p.name
			return false
		changed.append(p)
	if changed.size()!=edits.size():
		message="The workforce changed. Discard changes and try again."
		return false
	var scouts=roster.filter(func(w):return w.role=="scout")
	if g.s.get("trade_intro","")=="scout" and not workers(roster,"scout").any(func(p):return focus(p)=="village"):
		message="Keep one scout on Village to finish the lesson. Assign a second scout for Specialist."
		return false
	for duty in ["village","specialist"]:
		if scouts.filter(func(p):return focus(p)==duty).size()>1:
			message="Only one scout can lead each search."
			return false
	for duty in ["stand","rum","restaurant"]:
		var count_assigned=workers(roster,"salesperson").filter(func(p):return focus(p)==duty).size()
		if count_assigned>g.town.count(duty) and changed.any(func(p):return p.role=="salesperson" and focus(p)==duty):
			message="No free %s. Choose a different assignment."%SHOP_NAMES[duty]
			return false
	if changed:
		if g.s.get("trade_intro","")=="scout" and changed.any(func(p):return p.role=="scout" and frozen(g,p)):
			if changed.filter(func(p):return p.role=="scout" and frozen(g,p)).size()>1 and not g.workers("scout"):
				message="One locked worker can switch to scouting during this lesson."
				return false
			g.s.scout_shift_used=true
		for p in g.s.people:
			if not edits.has(p.id):continue
			apply_row(p,edits[p.id])
			p.shift=g.now()
		g.town.stats()
		g.economy.recompute()
		g.land.refresh()
		g.note("Confirmed %d changes. New shifts last 24 hours."%changed.size())
	clear()
	return true
