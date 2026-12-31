extends RefCounted
## One incident per rig, recorded on the save rather than tied to a loaded scene.
const GRACE=90
static func risk(r,distance)->float:
	return minf(.35,.06*distance/600.)*{"truck":.65,"train":.08}.get(r.kind,1.)*(.25 if r.get("escort",false) else 1.)
static func alert(t,line):
	t.happened.emit("freight",{"line":line})
static func support(v,delta):
	v.loyalty=clampi(int(v.get("loyalty",75))+delta,0,100)
static func attack(t,r,key,at,roll=-1.):
	if t.day<3 or not r.cargo or r.has("threat"): return
	var farm=t.civic.estates.get(key,{})
	if not farm: return
	r.trips=int(r.get("trips",0))+1
	if roll<0: roll=float(hash(str(t.day,key,r.bought,r.trips,r.driver))%10000)/10000.
	if roll>=risk(r,farm.distance): return
	r.threat={"site":key,"until":at+GRACE}
	alert(t,"Ambush near %s • L → Logistics within 90 min to save the load"%farm.name)
static func resolve(t,r,how):
	if not r.has("threat"): return false
	var farm=t.civic.estates.get(r.threat.site,{})
	var rescued=how=="escort" and r.get("escort",false)
	if how=="rescue":
		if t.trade.now()>r.threat.until or t.money<30: return false
		t.book(-30,"fleet_cost","Convoy rescue")
		rescued=true
	if not rescued:
		r.cargo.clear()
		r.lost=int(r.get("lost",0))+1
		if farm: support(farm,-3)
	alert(t,"Convoy rescued • cargo moving" if rescued else "Load lost • −3 loyalty")
	r.erase("threat")
	r.next=maxf(t.trade.now()+1,r.next)
	return true
static func provision(t,r):
	if r.has("threat"): return
	var key=null
	for id in t.civic.routes:
		if is_same(t.civic.routes[id],r): key=id
	if key==null: return
	var tx="escort:%s:%d"%[key,t.day]
	if r.get("escort",false):
		r.escort=false
	elif t.money>=6 or t.civic.transactions.has(tx):
		t.book(-6,"fleet_cost","Escort • first shift",tx)
		r.escort=true
static func reinforce(t,v):
	if t.money<100 or v.defense>=12: return
	t.book(-100,"civic","Protection • "+v.name)
	v.capital=v.get("capital",0)+50
	v.defense+=3
static func watch(t):
	if t.day<3 or t.minute<600 or t.civic.get("patrol_day",0)==t.day: return
	t.civic.patrol_day=t.day
	for key in t.civic.estates:
		var v=t.civic.estates[key]
		if v.get("inactive",false): continue
		var strength=mini(12,2+int(t.day/4)+int(v.trees/8))
		var good=v.defense>=strength
		support(v,1 if good else -2)
		if (t.day+int(hash(key)%4))%5!=0: continue
		if good:
			support(v,8)
			alert(t,"Raid repelled at %s • +8 loyalty"%v.name)
		else:
			var taken=0
			for lot in v.stock:
				var n=mini(lot.n,strength-v.defense-taken)
				taken+=n
				lot.n-=n
			v.stock=v.stock.filter(func(x):return x.n>0)
			support(v,-15)
			var line=t.civic.get("track",{}).get(key,{})
			if line and not line.get("broken",false):
				line.broken=true
				alert(t,"Rail cut at %s • repair in Logistics for $200"%v.name)
			alert(t,"%s raided • lost %d crates and 15 loyalty. L → Logistics to reinforce."%[v.name,taken])
