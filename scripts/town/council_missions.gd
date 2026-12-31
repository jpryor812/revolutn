extends RefCounted
## One dated assignment per firm. Scene streaming only reads the record.
## Company clock starts at Day 1 × 1440, one day ahead of Trade.now().
const Councils=preload("res://scripts/town/councils.gd")
const Sites=preload("res://scripts/world/rival_sites.gd")
const Freight=preload("res://scripts/town/freight.gd")
const DAY=1440
const MEETING=240
const MAX_PARTNERS=4
const DELEGATES=["","Marta Cruz","Lola Ríos","Eva Peña"]
const LIMITS=[0,4,6,8]
var roads={}

func reset():
	roads.clear()

# Curves are derived from the persistent office and flag coordinates. Do not
# store nodes or sampled arrays in a save, or connect across a river directly.
func road(g,i,k):
	var origin=Sites.world(i,Vector2(-3.,31.))
	var flag=g.place(k+3)
	var key=[origin,flag]
	if roads.has(key): return roads[key]
	var path=Curve2D.new()
	path.bake_interval=1.5
	path.add_point(origin)
	path.add_point(Sites.world(i,Vector2(-2.,10.)))
	path.add_point(Sites.world(i,Vector2(0.,-62.)))
	var net=Freight.map().network
	var start=net.get_closest_point(path.get_point_position(2))
	var end=net.get_closest_point(flag)
	var pts=net.get_point_path(start,end)
	for p in pts:
		if p.distance_to(flag)<3.: break
		if p.distance_to(path.get_point_position(path.point_count-1))>.01: path.add_point(p)
	# Stand opposite the flag so the leader and visitor can face each other.
	path.add_point(flag+Vector2(-1.45 if (k+3)%2==0 else 1.45,.65))
	roads[key]=path
	return path

func point(g,q,at):
	var path=road(g,int(q.firm),int(q.index))
	var progress=clampf((at-q.start)/float(q.arrival-q.start),0.,1.)
	if at>=q.leave: progress=clampf((q.home-at)/float(q.home-q.leave),0.,1.)
	return path.sample_baked(path.get_baked_length()*progress)

static func count(g,i):
	return g.s.villages.filter(func(v):return v.owner==i).size()

static func eligible(g,k,i,stamp):
	var v=g.s.villages[k]
	# The two introductory councils, San Plátano, and the scripted mine rescue
	# keep their original stories. Paid defenses are never bought out.
	if (k<3 and not g.t.civic.has("estate")) or v.get("mandate",false) or v.has("mine") or (v.owner<0 and v.get("paid",false)) or v.has("picks"): return false
	if v.owner==i or v.has("vote") or v.get("envoy_retry",0)>stamp: return false
	if v.owner>=0 and Councils.protected(g,v,i): return false
	if g.s.get("envoys",[]).any(func(q):return q.index==k): return false
	return count(g,i)<MAX_PARTNERS

# Purchase the task materials at Hale’s prices. Field assignments use the
# envoy's travel and meeting time. The defense roll applies to every task.
static func price(v,g):
	if v.owner>=0: return 300
	var job=g.request_type(v)
	if job in ["plant","blight","wedding"]: return g.donation_size({"key":job})*g.t.CRATE_PRICE
	if not g.BUILDS.has(job): return 0
	var spec=g.BUILDS[job]
	var total=0
	for item in spec.cost: total+=spec.count*spec.cost[item]*g.t.price(item)
	return total

func choose(g,i,stamp):
	var f=g.s.firms[i]
	# Keep two closes of payroll in the bank. A second route also needs
	# a funded second schooner before adding another revenue share.
	var reserve=2*(f.payroll+f.special_pay+f.expenses)
	if f.boats<2 and count(g,i)>0: reserve+=int(g.t.trade.data().fleet.schooner.price)
	var candidates=[]
	for k in g.s.villages.size():
		if not eligible(g,k,i,stamp): continue
		var v=g.s.villages[k]
		if price(v,g)+reserve>f.cash: continue
		var rank=40*int(v.owner>=0)+10*int(v.lead!=i)+k
		# Imperial Fruit travels to La Ceiba early, near the coastal pass.
		if i==1 and k==5 and v.owner<0: rank=-1
		candidates.append([rank,k])
	candidates.sort_custom(func(a,b):return a[0]<b[0])
	return candidates[0][1] if candidates else -1

func issue(g,i,k,stamp):
	if not eligible(g,k,i,stamp): return {}
	if not g.s.has("envoys"): g.s.envoys=[]
	if g.s.envoys.any(func(e):return e.firm==i): return {}
	var v=g.s.villages[k]
	var firm=g.s.firms[i]
	var funding=price(v,g)
	if firm.cash<funding:return {}
	var travel=maxi(180,ceili(road(g,i,k).get_baked_length()/2.35))
	var q={"firm":i,"delegate":DELEGATES[i],"index":k,"village":v.name,
		"incumbent":v.owner,"start":stamp,"arrival":stamp+travel,"leave":stamp+travel+MEETING,
		"home":stamp+travel*2+MEETING,"cost":funding,"spent":0,"outcome":"","arrived":false,
		"roll":posmod(hash("%s/%d/%d"%[v.name,i,stamp]),9)-4}
	g.s.envoys.append(q)
	var dest=v.name if v.seen[0] else "an independent council" if v.owner<0 else "a rival council"
	g.print_news("%s has sent %s to %s. Talks end %s. Check M for updates."%[g.firm(i),q.delegate,dest,g.ui.when(q.leave)],true)
	return q

func decide(g,q):
	if q.outcome!="": return
	var i=int(q.firm)
	var v=g.s.villages[int(q.index)]
	var f=g.s.firms[i]
	if v.get("mandate",false) or v.owner!=q.incumbent or (v.owner<0 and v.get("paid",false)) or v.has("picks") or v.has("vote"):
		q.outcome="The council made another commitment."
	elif count(g,i)>=MAX_PARTNERS or f.cash<q.cost:
		q.outcome="The company withdrew its offer."
	elif v.owner>=0 and Councils.protected(g,v,i):
		q.outcome="The council declined to reopen its pact."
	else:
		q.spent=q.cost
		f.cash-=q.cost
		f.profit-=q.cost
		f.council_costs=int(f.get("council_costs",0))+q.cost
		if v.owner>=0:
			q.outcome="A vote is open." if Councils.offer(g,v,i,LIMITS[i]) else "The incumbent held."
		elif f.defense+q.roll<g.battle_size(count(g,i)):
			q.outcome="The defense failed."
			v.envoy_retry=g.now()+2*DAY
			var place=v.name if v.seen[0] else "an uncharted village"
			g.print_news("%s lost the defense at %s. "%[g.firm(i),place]+("Talks reopen in two days." if g.t.civic.has("estate") else "Its flag is marked on M for two days."),true)
		else:
			q.outcome="Partnership secured."
			if g.request_type(v)=="plant": v.planted=3
			g.settle_village(v,i)
			if not v.seen[0]:
				var news="%s signed with an uncharted village. Discover the council to learn the terms."%g.firm(i)
				g.co.main.story.wire.notice("NEW PARTNERSHIP",news)
				g.print_news(news,true)
	v.last_visit={"firm":i,"at":q.leave,"entry":v.entry,"outcome":q.outcome}
	if v.seen[0] and v.owner!=i and not v.has("vote") and q.outcome!="The defense failed.":
		g.print_news("%s at %s • %s"%[g.firm(i),v.name,q.outcome])

func advance(g):
	if not g.t.civic.get("charter",false): return
	var stamp=g.now()
	var s=g.s
	if not s.has("envoys"): s.envoys=[]
	if not s.has("next_envoy"): s.next_envoy=[0,s.start+300,s.start+DAY*2,s.start+DAY*4]
	for q in s.envoys.duplicate():
		if stamp>=q.arrival and not q.arrived:
			q.arrived=true
			var v=s.villages[int(q.index)]
			g.find_village(v,int(q.firm))
			if v.seen[0] and v.owner==q.incumbent:
				g.print_news("%s is meeting the council at %s until %s."%[q.delegate,v.name,g.ui.when(q.leave)],true)
		if stamp>=q.leave: decide(g,q)
		if stamp>=q.home:
			s.envoys.erase(q)
			s.next_envoy[int(q.firm)]=q.home+(5+posmod(int(q.roll),4))*DAY
	for i in range(1,4):
		if stamp<s.next_envoy[i] or s.envoys.any(func(q):return q.firm==i): continue
		var k=choose(g,i,stamp)
		if k>=0: issue(g,i,k,stamp)
		else: s.next_envoy[i]=stamp+DAY

func map_rows(g,out):
	for q in g.s.get("envoys",[]):
		var firm=g.firm(int(q.firm))
		var detail="Returning to headquarters" if q.outcome!="" else "Council meeting ends "+g.ui.when(q.leave)
		out.append([point(g,q,g.co.now()),firm+" envoy",g.posts.COLORS[q.firm],detail])
		if q.outcome=="" and not g.s.villages[int(q.index)].seen[0]:
			out.append([g.place(int(q.index)+3),"Council lead","f8bd50","Arrive before "+g.ui.when(q.leave)])
	for k in g.s.villages.size():
		var v=g.s.villages[k]
		if v.owner<0 and v.get("envoy_retry",0)>g.now() and not v.seen[0]:
			out.append([g.place(k+3),"Defense failed","f8bd50","A council needs help"])
