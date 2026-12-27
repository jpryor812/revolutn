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
		g.t.civic.estates[key]={"name":v.name,"trees":4,"capacity":16,"stock":[],"next":g.t.trade.now()+360,"distance":maxi(120,roundi(2*d.distance_to(home))),"defense":0,"xy":[d.x,d.y],"loyalty":TRUST[v.entry]}
	var e=g.t.civic.estates.get(key,{})
	if not e: return
	e.inactive=v.owner!=0 or v.has("picks") or v.get("trouble","")!=""
	e.owner=v.owner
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
static func irrigation_price(g,v):
	return g.village_price()*(2 if v.get("short_entry",false) else 3)
static func enter(g,v):
	if v.has("mine"): return
	if not g.open(v) or v.get("paid",false) or not v.seen[0]: return
	if v.entry=="economic":
		var price=irrigation_price(g,v)
		if g.t.money<price: return
		g.t.book(-price,"civic","Irrigation • "+v.name)
	elif v.entry!="service" or not g.requests_done(v): return
	g.settle_village(v,0)
	g.partner(v)
	g.refresh()
static func protected(g,v):
	return v.owner<0 or g.co.clock.day<v.hired+5 or v.support[int(v.owner)]>75
static func offer(g,v,i,pct):
	if i<0 or i>3 or not v.seen[i] or v.owner<0 or pct<3 or pct>10: return false
	if not v.has("vote"):
		if v.owner==i or protected(g,v): return false
		v.vote={"until":g.now()+4320,"offers":[0,0,0,0]}
		v.vote.offers[int(v.owner)]=v.rate if v.rate else (g.t.trade.partner_percent() if v.owner==0 else 3)
		if v.seen[0]: g.print_news("Council vote • "+v.name+" • Match their terms within three days on M",true)
	if g.now()>=v.vote.until or pct<=v.vote.offers[i]: return false
	v.vote.offers[i]=pct
	return true
static func score(v,i):
	return v.support[i]+5*v.vote.offers[i] if v.seen[i] and v.vote.offers[i]>0 else -1
static func settle(g,v):
	if not v.has("vote") or g.now()<v.vote.until: return false
	var old=int(v.owner)
	var best=old
	for i in 4:
		if score(v,i)>score(v,best): best=i
	var e=g.t.civic.estates[v.site]
	v.rate=int(v.vote.offers[best])
	v.erase("vote")
	if best!=old:
		if old>0 and g.s.firms[old].get("track",{}).has(v.site) and not e.has("rail_owner"): e.rail_owner=old
		v.owner=best
		v.hired=g.co.clock.day
		e.loyalty=v.support[best]
		e.next=g.t.trade.now()+360
		e.stock.clear()
		v.erase("picks")
		if best==0 and not v.has("residents"): g.partner(v)
	if v.seen[0]: g.print_news("%s voted for %s at %d%% • fields and buildings stay, loaded cargo returns"%[v.name,g.firm(best),v.rate],true)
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
			if g.t.civic.get("last_dividend_day",-1)==d-1: Safety.support(e,1)
			if v.get("trouble","")!="": Safety.support(e,-2)
		else:
			var f=g.s.firms[int(v.owner)]
			Safety.support(e,1 if f.cash>0 and e.defense>0 else -2)
		v.support[int(v.owner)]=e.loyalty
		for i in range(1,4):
			if d*1440>=g.s.start+(k+2+(i-int(v.lead)+3)%3)*1440: g.find_village(v,i)
			if not v.seen[i] or g.s.firms[i].cash<100: continue
			if v.owner!=i and (k+d+i)%4==0: offer(g,v,i,8)
			elif v.owner==i and v.has("vote"): offer(g,v,i,6)
		settle(g,v)
static func council(ui,g,v,items):
	initialize(g,v)
	if not v.seen[0]: return
	if v.owner<0:
		items.append(ui.text("Entry • %s   /   %d starting loyalty • 3%% of gross contracts"%[v.entry,TRUST[v.entry]]))
		if v.entry=="economic":
			var amount=irrigation_price(g,v)
			items.append(ui.row("Finance irrigation","No battle required",[ui.btn("Fund $%d"%amount,enter.bind(g,v),g.t.money<amount)]))
		elif v.entry=="service": items.append(ui.row("Complete the requests below" if v.tasks.size()>1 else "Complete the request below","No additional attack",[ui.btn("Sign",enter.bind(g,v),not g.requests_done(v))]))
		return
	var rate=v.rate if v.rate else (g.t.trade.partner_percent() if v.owner==0 else 3)
	items.append(ui.text("Loyalty %d / 100  •  %d%% of gross contract payments  •  Protected for five days or above 75 loyalty"%[v.support[int(v.owner)],rate]))
	if v.has("vote"):
		items.append(ui.text("Council closes "+ui.when(v.vote.until)+" • Incumbent wins ties. Trees and permanent works stay."))
		for i in 4:
			if v.vote.offers[i]: items.append(ui.text("%s • %d loyalty + %d%% × 5 = %d votes"%[g.firm(i),v.support[i],v.vote.offers[i],score(v,i)]))
	if v.has("vote") or (v.owner!=0 and not protected(g,v)):
		var buttons=[]
		for pct in [4,6,8,10]: buttons.append(ui.btn("%d%%"%pct,offer.bind(g,v,0,pct),v.has("vote") and v.vote.offers[0]>=pct))
		items.append(ui.row("Offer a share","Each 1% costs $10 per $1,000 sold",buttons))
