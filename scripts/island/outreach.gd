extends RefCounted
## Search and lab timers are fractions of completed work. Reassigning workers
## affects the remaining work only, and no field travel is needed.
var g
const DAY=1440.
const KINDS=["village","specialist"]
const VILLAGES=["Bahía Bonita","Las Palmas","Puerto Coral","El Manglar","Santa Clara","Valle Escondido","Piedra Azul","Los Arcos","San Miguel","El Cedro","La Guaira","La Ceiba","Río Verde","Buena Vista","Nueva Esperanza"]
const SPECIALISTS=[
	["Flora Pardo","botanist"],["Esteban Bigote","guard"],["Marina Vela","sales"],
	["Paco Verde","farmer"],["Clara Rueda","farmer"],["Lola Díaz","recruiter"],
	["Alba Flores","botanist"],["Inés Bravo","guard"],["Pepe Porto","sales"],
	["Rosa Luz","farmer"],["Carlos Soto","farmer"],["Ariel León","recruiter"],
	["Tito Palma","botanist"],["Rafa Cruz","guard"],["Ana Río","sales"]]
const Lab=preload("res://scripts/town/lab_tree.gd")
const projects=["Cavendish","Plantain","Lady Finger","Red Dacca","Pisang Raja","Blue Java","Purple Majesty","Golden Emperor"]

static func migrate(f):
	var old=f.get("completed",[])
	f.tree={"known":["Gros Michel"],"target":"","last":[],"progress":{}}
	f.strain="Gros Michel"
	f.completed=[]
	f.yield_bonus=0
	f.bonus={}
	for n in [0,4]:
		if n in old:
			f.completed.append(int(n==4))
			f.tree.known.append(projects[f.completed.back()])
	f.research=-1
	f.progress=0.

var data={"owners":{}}

func setup(game): g=game

func prepare(f):
	f.merge({"tree":{"known":["Gros Michel"],"target":"","last":[],"progress":{}},"strain":"Gros Michel","villages":[],"specialists":[],"search":{"village":0.,"specialist":0.},
		"research":-1,"completed":[],"progress":0.,"outreach_elapsed":0.})

func _period(f,kind):
	var power=f.levels.scout+f.bonus.get("scout",0)
	for w in f.workers:
		if w.job=="scout" and w.focus==kind and w.get("down",0.)<=g.now:
			power+=w.levels.scout
	if f[kind+"s"].is_empty():
		return (DAY if kind=="specialist" else 2.*DAY)/(1.+.2*(power-1))
	return DAY*maxf(1.,10.-.5*power)

func eta(f,kind):
	if _next_index(f,kind)<0: return 0
	return maxi(1,ceili((1.-f.search[kind])*_period(f,kind)-0.000001))

func _next_index(f,kind):
	# Cover the home coast first, then compete for unsigned contacts on
	# other coasts. A rival's deal never costs us a whole search period.
	var known={}
	for c in f[kind+"s"]: known[c.name]=true
	var total=VILLAGES.size() if kind=="village" else SPECIALISTS.size()
	var coasts=g.firms.size()
	for offset in coasts:
		for n in range((f.id+offset)%coasts,total,coasts):
			var contact=VILLAGES[n] if kind=="village" else SPECIALISTS[n][0]
			if not known.has(contact) and not data.owners.has(contact): return n
	return -1

func _report(f,kind,n):
	var c={"signed":false,"kind":kind,"job":""}
	if kind=="village":
		var crates=6+n%3*2
		c.merge({"name":VILLAGES[n],"cost":35*crates,"benefit":"Up to %d crates each midnight"%crates,"supply":crates})
	else:
		c.merge({"name":SPECIALISTS[n][0],"cost":135,"benefit":"Level 5 "+SPECIALISTS[n][1]})
		c.job=SPECIALISTS[n][1]
	f[kind+"s"].append(c)
	g.notify("Scouts found %s   •   M to review"%c.name,f.id)
	g.changed()

func problem(f,c):
	if not c or c.get("kind","") not in KINDS or not f[c.kind+"s"].any(func(other):return is_same(c,other)): return "No contact"
	if c.signed: return "Signed"
	if data.owners.has(c.name): return "Signed by "+g.firms[data.owners[c.name]].name
	if c.kind=="specialist":
		var blocked=g.economy.hire_problem(f)
		if blocked: return blocked
	if c.cost>f.cash: return "Need $%d more"%(c.cost-f.cash)
	return ""

func sign(f,c):
	if problem(f,c)!="" or not g.pay(f,c.cost,c.name): return false
	c.signed=true
	data.owners[c.name]=f.id
	if c.kind=="specialist":
		var w=g.add_worker(f,c.job,c.name)
		w.levels[c.job]=5
		w.specialist=true
	g.award(f,5)
	g.notify("%s %s %s"%[f.name,"recruited" if c.job else "partnered with",c.name])
	g.changed()
	return true

func research_problem(f,index):
	if index<0 or index>=projects.size(): return "Unknown variety"
	if not g.count(f,"research_bench"): return "Build a research lab"
	if not Lab.open(f,projects[index]): return "Check breeding parents"
	if f.research==index: return "In progress"
	return ""

func research(f,index):
	if research_problem(f,index)!="": return false
	f.research=index
	Lab.choose(f,projects[index])
	f.progress=float(f.tree.progress.get(f.tree.target,0.))/Lab.VARIETIES[f.tree.target].cost
	g.changed()
	return true

func grow(f,strain):
	if not Lab.known(f,strain): return false
	f.strain=strain
	if g.market:
		for o in f.offers+f.bids: g.market._price(f,o)
	g.changed()
	return true

func points(f):
	var efficiency=0.
	for b in f.buildings:
		if b.key=="research_bench": efficiency+=clampf(b.hp/b.max_hp,0.,1.)
	return efficiency*(4.+g.skill(f,"botanist")*2.)

func research_eta(f):
	if f.research<0: return 0
	var rate=points(f)
	if rate<=0.: return -1
	return maxi(1,ceili((1.-f.progress)*Lab.VARIETIES[projects[f.research]].cost*DAY/rate-.000001))

func _search(f,kind,minutes):
	# A full bar with no report left stays full. Ownership is permanent.
	while minutes>0. and f.search[kind]<1.:
		var period=_period(f,kind)
		var remaining=(1.-f.search[kind])*period
		if minutes+0.000001<remaining:
			f.search[kind]+=minutes/period
			return
		var n=_next_index(f,kind)
		if n<0:
			f.search[kind]=1.
			return
		minutes-=remaining
		f.search[kind]=0.
		_report(f,kind,n)

func tick(dt):
	for f in g.firms:
		f.outreach_elapsed+=dt
		var step=floori(f.outreach_elapsed+0.000001)
		if step<=0: continue
		f.outreach_elapsed-=step
		for kind in KINDS: _search(f,kind,float(step))
		if f.research<0: continue
		var name=projects[f.research]
		var cost=Lab.VARIETIES[name].cost
		var done=Lab.advance(f,points(f)*step/DAY)
		f.progress=float(f.tree.progress.get(name,0.))/cost
		if done:
			f.completed.append(f.research)
			f.research=-1
			f.tree.target=""
			f.progress=0.
			g.award(f,6)
			if f.id and Lab.price(done)>=Lab.price(f.strain): grow(f,done)
			g.notify(done+" bred   •   U to grow it",f.id)

func midnight(f):
	for c in f.villages:
		if not c.signed: continue
		var free=g.economy.capacity(f)-f.crates-f.dock_crates
		var received=clampi(free,0,c.supply)
		c.accepted=received
		f.crates+=received
		g.notify(c.name+"   •   "+("%d crates delivered"%received if received else "No warehouse space"),f.id)
	if f.id==0: return
	var reserve=175+2*g.economy.wages(f)
	for c in f.specialists+f.villages:
		if f.cash>=reserve+c.cost and not problem(f,c): self.sign(f,c)
	if f.research<0:
		for index in projects.size():
			if research(f,index): break
