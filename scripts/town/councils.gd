extends RefCounted
## Political data belongs to the village. The physical site survives a change of owner.
const Safety=preload("res://scripts/town/interception.gd")
const ENTRY=["military","economic","service"]
const TRUST={"military":65,"economic":55,"service":75}
static func initialize(g,v):
	var idx=g.s.villages.find(v)
	if not v.has("entry"): v.entry=ENTRY[posmod(idx+int(g.s.get("rotation",0)),3)]
	if not v.has("support"): v.support=[50,50,50,50]
	if not v.has("rate"): v.rate=0
	if v.owner<0: return
	var key="v%d"%idx
	if not v.has("site"):
		var d=g.place(idx+3)
		var home=g.t.VL.RL.CENTER
		v.site=key
		g.t.civic.estates[key]={"name":v.name,"trees":4+int(v.get("planted",0)),"capacity":16,"stock":[],"next":g.t.trade.now()+g.t.Industrial.interval(g.t),"distance":maxi(120,roundi(2*d.distance_to(home))),"defense":0,"xy":[d.x,d.y],"loyalty":TRUST[v.entry]}
	var e=g.t.civic.estates.get(key,{})
	if not e: return
	preload("res://scripts/town/freight_district.gd").initialize(g.t,e,key,v)
	var was_inactive=e.get("inactive",false)
	e.inactive=v.owner!=0 or v.has("picks") or v.get("trouble","")!=""
	if was_inactive and not e.inactive: e.next=g.t.trade.now()+g.t.Industrial.interval(g.t)
	e.owner=v.owner
	if g.t.civic.has("estate") and v.owner==0: e.share_pct=v.rate if v.rate else g.t.trade.partner_percent()
	e.public=v.seen[0]
	v.support[int(v.owner)]=e.loyalty
static func sync(g):
	if not g.active: return
	var pct=0
	for v in g.s.villages:
		initialize(g,v)
		if v.owner==0 and not v.has("picks") and v.get("trouble","")=="":
			pct+=v.rate if v.rate else g.t.trade.partner_percent()
	if g.t.civic.get("bay","") in ["home","race"]: pct+=g.t.trade.partner_percent()
	g.t.civic.dividend_pct=pct
static func enter(g,v):
	if v.has("mine"): return
	if not g.open(v) or v.get("paid",false) or not v.seen[0]: return
	g.buy_village(v)

static func protected(g,v,challenger=0):
	if v.owner<0 or g.co.clock.day<v.hired+5 or v.has("picks"): return true
	# Road incidents can change loyalty between the morning tally and a vote.
	var estate=g.t.civic.estates.get(v.get("site",""),{})
	if estate: v.support[int(v.owner)]=estate.loyalty
	if v.support[int(v.owner)]<=75:return false
	# A loyal incumbent will only hear a challenger with strong local backing.
	return challenger!=0 or v.owner==0 or int(v.support[0])<80

static func relief(g,v):
	if v.owner<=0 or not v.seen[0] or v.support[0]>=90: return
	if not g.t.civic.has("estate") and not g.co.near(g.place(3+g.s.villages.find(v)),14.):return
	if v.get("relief_day",-1)==g.co.clock.day or g.t.money<500:return
	if not g.t.book(-500,"civic","Local works • "+v.name):return
	v.relief_day=g.co.clock.day
	v.support[0]=mini(90,v.support[0]+10)
	g.print_news("%s • Public works raised your local support to %d."%[v.name,v.support[0]],true)

static func at_limit(g,i):
	return i>0 and g.t.civic.get("charter",false) and g.s.villages.filter(func(v):return v.owner==i).size()>=4
static func offer(g,v,i,pct):
	if i<0 or i>3 or not v.seen[i] or v.owner<0 or pct<3 or pct>10: return false
	if not v.has("vote"):
		if v.owner==i or protected(g,v,i) or at_limit(g,i): return false
		v.vote={"until":(int(g.now())/1440+3)*1440-1,"offers":[0,0,0,0]}
		v.vote.offers[int(v.owner)]=v.rate if v.rate else (g.t.trade.partner_percent() if v.owner==0 else 3)
		if v.seen[0]:
			g.print_news("%s • %s opened a three-day vote at %d%%. Review support and offers on M."%[v.name,g.firm(i),pct],true)
	if g.now()>=v.vote.until or pct<=v.vote.offers[i]: return false
	v.vote.offers[i]=pct
	return true
static func score(v,i):
	return v.support[i]+5*v.vote.offers[i] if v.seen[i] and v.vote.offers[i]>0 else -1
static func settle(g,v):
	if not v.has("vote") or g.now()<v.vote.until: return false
	var old=int(v.owner)
	var best=old
	var e=g.t.civic.estates[v.site]
	v.support[old]=e.loyalty
	for i in 4:
		if score(v,i)>score(v,best) and not at_limit(g,i): best=i
	var tally="%s won with %d votes at %d%%."%[g.firm(best),score(v,best),v.vote.offers[best]]
	if best!=0 and v.vote.offers[0]>0:
		tally+=" You had %d."%score(v,0)
		tally+=" The incumbent wins ties." if score(v,best)==score(v,0) else (" Open Republic → Villages to fund local works." if g.t.civic.has("estate") else " Fund local works at the flag to build support.")
	v.rate=int(v.vote.offers[best])
	v.erase("vote")
	if best!=old:
		if old>0 and g.s.firms[old].get("track",{}).has(v.site) and not e.has("rail_owner"): e.rail_owner=old
		v.owner=best
		v.hired=g.co.clock.day
		e.loyalty=v.support[best]
		e.next=g.t.trade.now()+g.t.Industrial.interval(g.t)
		v.erase("paid")
		v.trouble=""
		v.erase("picks")
		if best==0:
			# A vote reserves the flag. No income or volunteers until the defense succeeds.
			v.owner=-1
			v.mandate=true
			e.owner=-1
			e.inactive=true
			for key in ["defenders","public_at","claim","checked_in","contested","column_offset","fight_started"]: v.erase(key)
			g.draw_tasks(v)
			tally+=(" Open Republic → Villages to visit the council." if g.t.civic.has("estate") else " Return to the flag to finish the task and defend the village.")

	if v.seen[0]:
		if v.has("picks"): tally+=" Invite residents under Republic → Villages."
		g.print_news(v.name+" • "+tally,true)
		if best!=old and g.co is Node: g.co.main.story.wire.notice("PARTNERSHIP CHANGED",v.name+" • "+tally)
	g.refresh()
	return true
static func day(g,d):
	sync(g)
	for k in g.s.villages.size():
		var v=g.s.villages[k]
		if v.owner<0 or not v.has("site") or v.get("council_day",-1)==d: continue
		v.council_day=d
		var e=g.t.civic.estates[v.site]
		if v.owner==0:
			var paid_day=e.get("payment_day",-1) if g.t.civic.has("estate") else g.t.civic.get("last_dividend_day",-1)
			if paid_day==d-1: Safety.support(e,1)
			if v.get("trouble","")!="": Safety.support(e,-2)
		else:
			var f=g.s.firms[int(v.owner)]
			Safety.support(e,1 if f.cash>0 and e.defense>0 else -2)
		v.support[int(v.owner)]=e.loyalty
		if g.t.civic.get("charter",false):
			if v.owner>0 and v.has("vote"):offer(g,v,int(v.owner),6)
			settle(g,v)
			continue
		for i in range(1,4):
			if d*1440>=g.s.start+(k+2+(i-int(v.lead)+3)%3)*1440: g.find_village(v,i)
			if not v.seen[i] or g.s.firms[i].cash<100: continue
			if v.owner!=i and (k+d+i)%4==0: offer(g,v,i,8)
			elif v.owner==i and v.has("vote"): offer(g,v,i,6)
		settle(g,v)
static func council(ui,g,v,items):
	initialize(g,v)
	if not v.seen[0]: return
	var idx=g.s.villages.find(v)
	var district=preload("res://scripts/town/freight_district.gd")
	var site=g.t.civic.estates.get(v.get("site",""),{"name":v.name,"capacity":16})
	district.initialize(g.t,site,"v%d"%idx,v)
	if site.has("district"):items.append(ui.text(district.benefit(site)))
	for q in g.s.get("envoys",[]):
		if q.index!=idx or q.outcome!="":continue
		var status="Meeting now" if q.arrived else "En route"
		var action=[]
		if q.arrived and g.co.near(g.place(3+idx),14.):
			action.append(ui.btn("Discuss trade",g.co.main.management.panel.meet_firm.bind(int(q.firm)),false,false,155.))
		items.append(ui.row("%s • %s"%[q.delegate,g.firm(q.firm)],"%s • Talks end %s"%[status,ui.when(q.leave)],action))
	if v.owner<0:
		items.append(ui.text("Complete one task and defend the village   /   %d%% of gross contracts"%(v.rate if v.get("mandate",false) else g.t.trade.partner_percent())))
		return
	var rate=v.rate if v.rate else (g.t.trade.partner_percent() if v.owner==0 else 3)
	items.append(ui.text("Loyalty %d / 100  •  %d%% of gross contract payments"%[v.support[int(v.owner)],rate]))
	if v.owner==0 and not v.has("vote"):
		items.append(ui.text("Rivals can challenge from Day %d if loyalty falls to 75 or below."%(v.hired+5)))
	if v.owner>0:
		var here=g.co.near(g.place(3+idx),14.)
		var note="At the flag • +10 support daily" if here else "Visit the flag • +10 support daily"
		if v.support[0]>=90:note="Local support at maximum"
		elif v.get("relief_day",-1)==g.co.clock.day:note="Works funded today"
		var locked=not here or g.t.money<500 or v.support[0]>=90 or v.get("relief_day",-1)==g.co.clock.day
		items.append(ui.row("Your support • %d / 90"%v.support[0],note,[ui.btn("Works $500",relief.bind(g,v),locked,false,145.)]))
		if not v.has("vote"):
			items.append(ui.text("From Day %d, offer a share to open a three-day vote. Above 75 loyalty, earn 80 local support first. Each 1%% adds 5 votes."%(v.hired+5)))
	if v.has("vote"):
		items.append(ui.text("Council closes "+ui.when(v.vote.until)+" • Incumbent wins ties. Trees and permanent works stay."))
		for i in 4:
			if v.vote.offers[i]: items.append(ui.text("%s • %d loyalty + %d%% × 5 = %d votes"%[g.firm(i),v.support[i],v.vote.offers[i],score(v,i)]))
	if v.has("vote") or (v.owner!=0 and not protected(g,v)):
		var buttons=[]
		for pct in [4,6,8,10]: buttons.append(ui.btn("%d%%"%pct,offer.bind(g,v,0,pct),v.has("vote") and v.vote.offers[0]>=pct))
		items.append(ui.row("Offer a share","Each 1% costs $10 per $1,000 sold",buttons))
