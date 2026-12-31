extends RefCounted
## A rooted tree of paid segments. A second station uses the nearest connected junction.
const COST=12
static func point(t,key)->Vector2:
	var home=t.VL.RL.CENTER
	if key=="": return home
	var e=t.civic.estates.get(key,{})
	if e.has("xy"): return Vector2(e.xy[0],e.xy[1])
	return home+Vector2(float(e.get("distance",0))*.5,0)

static func path(t,key)->Array:
	var net=t.civic.get("track",{})
	var parts=[]
	while key!="":
		if not net.has(key) or key in parts or net[key].get("broken",false) or not net[key].get("access",true): return []
		parts.append(key)
		key=net[key].parent
	parts.append("")
	return parts
static func quote(t,key):
	var from=""
	var pos=point(t,key)
	var d=pos.distance_to(point(t,from))
	for k in t.civic.get("track",{}):
		if k==key or not path(t,k): continue
		var link=point(t,k).distance_to(pos)
		if link<d:
			from=k
			d=link
	return {"parent":from,"meters":maxi(1,ceili(d)),"cost":maxi(1,ceili(d))*COST,"owner":0,"access":true}
static func length(t,a,b):
	var start=path(t,a)
	var end=path(t,b)
	if not start or not end: return INF
	while start and end and start.back()==end.back():
		start.pop_back()
		end.pop_back()
	var meters=0.
	for key in start+end: meters+=t.civic.track[key].meters
	return meters
static func road(t,a,b):
	var slower=1.75
	for k in [a,b]:
		if k!="": slower=minf(slower,t.civic.estates.get(k,{}).get("speed",1.))
	return point(t,a).distance_to(point(t,b))/slower
static func build(t,key):
	if not t.civic.estates.has(key): return false
	if not t.civic.has("track"): t.civic.track={}
	if t.civic.track.has(key):
		var old=t.civic.track[key]
		if not old.get("broken",false) or t.money<200: return false
		old.broken=false
		t.book(-200,"materials","Line repair")
		return true
	if t.civic.estates[key].get("inactive",false): return false
	var next=quote(t,key)
	if next.cost>t.money: return false
	t.civic.track[key]=next
	t.book(-next.cost,"civic","Rail • "+t.civic.estates[key].name)
	return true

## The former partner keeps its line. Pay once for transit rights or build your own.
static func lease(t,key):
	var site=t.civic.get("estates",{}).get(key,{})
	var owner=int(site.get("rail_owner",-1))
	if owner<1 or owner>3 or site.get("inactive",false) or not site.get("public",false) or t.civic.get("track",{}).has(key): return false
	var segment=quote(t,key)
	var fee=ceili(segment.cost*.25)
	if not t.can_pay(fee): return false
	segment.owner=owner
	segment.fee=fee
	if not t.civic.has("track"): t.civic.track={}
	t.civic.track[key]=segment
	if not t.civic.has("toll_credits"): t.civic.toll_credits={}
	var credit=t.civic.toll_credits
	credit[str(owner)]=credit.get(str(owner),0)+fee
	t.book(-fee,"fleet_cost","Rail access • "+site.name)
	return true
