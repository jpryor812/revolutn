extends RefCounted
const Surprises=preload("res://scripts/hq/surprises.gd")
## A week contains 24 work hours. Only the turn button advances the books.
## Combat preparations draw from the next construction budget, never sales.
const Guards=preload("res://scripts/hq/guard_orders.gd")
const Review=preload("res://scripts/hq/week_review.gd")
const Letters=preload("res://scripts/hq/rival_proposals.gd")
const WORK=24
const TICKS=WORK*4
const SECONDS_PER_HOUR=24.
var resolving=false
var arrival=0.
var review=[]
var prep_clock=0.
var autosave_pending=false

static func date(week):
	return "Year %d   •   Week %d"%[1+int((week-1)/52),week]

func preparing(g):
	return g.s.get("prep",0.)>0 and not g.battle

func blocked(g):
	return (resolving or g.s.defense.get("tutorial",false) or g.battle or g.mission
		or g.landing.opening or g.s.get("trade_intro","") or g.build.selected
		or g.build.belt.visible or g.ui.pop.visible or g.ui.skills or g.workbench
		or g.race.specialists.card.is_open or preparing(g) or g.pending
		or g.s.get("attack_pending",false))

func tasks(g):
	var s=g.s
	var e=s.econ
	var rows=[]
	var offer=Letters.Trade.proposal(s)
	if offer and not offer.seen:rows.append(["Diplomacy","Review trade offer",offer.firm])
	var points=g.economy.Founder.budget(s.level,s.race.marks.size())-s.get("founder",{}).size()
	if points>0:rows.append(["Skills","Upgrade character (%d)"%points])
	if g.ui.sidebar.plan.edits:rows.append(["Hiring","Review job changes"])
	if g.workers("idle"):rows.append(["Hiring","Assign idle workers"])
	if s.passengers:rows.append(["Hiring","Meet new arrivals"])
	var petition=g.town.desk.petition
	if petition and not s.buildings.any(func(b):return b.kind==petition.kind and b.hp>0 and b.progress<1.):rows.append(["Settlement","Review petition"])
	for c in s.race.cards:
		if c.winner or c.close<=g.now():continue
		if not c.daily and g.race.interested(c):rows.append(["Recruiting","Offer salary to "+c.name,c.id])
		if g.race.pitches_left(c)>0:rows.append(["Recruiting","Pitch "+c.name,c.id])
	if e.get("arrears",0)>0:rows.append(["Shipping","Resolve upkeep"])
	elif not g.economy.road.docks:rows.append(["Works","Repair dock"])
	elif g.economy.outstanding(e).size()<g.economy.slots() and e.offers.any(func(o):return not g.economy.convoy(e.fleet,o).is_empty()):
		rows.insert(0 if not e.signed and s.orders>s.get("reviewed_orders",0) else rows.size(),["Shipping","Sign contracts"])
	if e.auctions.any(func(o):return o.source!=0 and not o.bid_cents):
		rows.append(["Shipping","Review bids"])
	if g.economy.outstanding(e) and g.economy.insights.haul<=0:rows.append(["Logistics","Arrange transport"])
	if not g.town.desk.target and g.sites("lab") and g.power("botanist") and s.varieties.size()<g.town.Lab.VARIETIES.size():rows.append(["Research","Choose research"])
	if g.council.c.convoy>g.now() or s.get("launch_week",{}).get("cart","")=="offered":rows.append(["Villages","Review convoy"])
	if s.get("short_since",-1)>=0 and not petition:rows.append(["Settlement","Check shortages"])
	if g.office.ready(g):rows.append(["Ledger","Upgrade office"])
	if g.race.eligible():rows.append(["Republic","Storm the palace"])
	return rows

func task(g):
	for row in tasks(g):
		if not row in review:return row
	return []

func act(g,skip=false):
	if preparing(g):
		fight(g)
		return
	if blocked(g):return
	var row=task(g)
	if row and not skip:
		review.append(row)
		if row[0]=="Diplomacy":
			if g.third:g.set_third(false)
			g.ui.open_trade(row[2])
			return
		if row[0]=="Skills":
			g.ui.open_skills()
			return
		if row.size()>2:g.race.choose(row[2])
		g.show_page(row[0])
		if row[1].begins_with("Offer salary") and g.race.specialists.card.is_open:
			g.race.specialists.offer_salary()
			g.race.specialists.card.refresh()
		if row[1]=="Review bids":
			g.ui.sidebar.jump_to_section("Bids")
			g.ui.refresh()
		return
	var remaining=tasks(g)
	var letter=Letters.Trade.proposal(g.s)
	if remaining or letter:
		var names=remaining.map(func(r):return r[1])
		var message="Still available this week\n"+", ".join(names) if names else ""
		if letter:message+=("\n\n" if message else "")+"The offer from %s expires at the end of this week."%Letters.Firms.CITIES[letter.firm]
		var offers=g.s.econ.offers
		if offers:
			var value=0
			for o in offers:value+=roundi(g.economy.price(o)*o.n)
			message+="\n\n%d unsigned exclusive%s worth $%d will open to rival bids. You cannot bid on buyers you pass."%[offers.size(),"s" if offers.size()!=1 else "",value]
		var count=g.economy.Market.entries(g.s.econ).size()
		if count:message+="\n%d sealed bid%s will close. Every win is binding."%[count,"s" if count!=1 else ""]
		g.pause_event("Finish Week %d?"%g.s.week,message+"\nOnly confirmed jobs carry forward.",[
			["Review first action",revisit.bind(g)],["End week anyway",advance.bind(g)],["Keep planning",Callable()]])
	else:advance(g)

func revisit(g):
	review.clear()
	var offer=Letters.Trade.proposal(g.s)
	if offer:offer.seen=false
	act(g)

func advance(g):
	if blocked(g):return
	resolving=true
	arrival=g.now()+WORK
	review.clear()
	g.close_page()
	g.paused=false
	var s=g.s
	var week=s.week
	var report=Review.resolve(g,TICKS)
	g.combat.motion.stamina=100.
	g.economy.recompute()
	g.town.stats()
	g.land.refresh()
	g.economy.update_stores()
	g.launch_week.tick(g)
	if s.defense.due<=g.now() and Surprises.claim(g,"raid"):s.attack_pending=true
	Letters.weekly(g)
	Review.close(g,report)
	g.note("Week %d   •   "%week+s.report)
	g.ui.dispatch_stamp=null
	g.ui.turn_refresh=0.
	resolving=false
	g.ui.refresh()
	g.ui.flash_time=0.
	if not s.get("quiet_reports",false):Review.show_last(g,true)
	elif g.pending:g.next_event()
	else:g.ui.flash("Week %d   •   "%week+s.report)
	autosave_pending=g.intro
	checkpoint(g)

# Events have live callbacks. Save only after their choices have been applied.
func checkpoint(g):
	if not autosave_pending or blocked(g):return
	autosave_pending=false
	if not g.write_save(g.auto_path):g.note("Weekly autosave failed. Use Save to keep a manual copy.")

func muster(g):
	if not g.s.get("attack_pending",false) or g.mission or g.battle or g.ui.pop.visible or g.pending or g.workbench or g.ui.skills or g.race.specialists.card.is_open:return
	g.s.erase("attack_pending")
	g.build.cancel()
	g.paused=false
	g.set_third(true)
	var duration=g.combat.warning_hours()
	g.s.prep=duration
	g.s.defense.warned=true
	g.s.defense.due=g.now()+duration
	prep_clock=0.
	var source="Radio intercept" if duration==6 else ("Watchtower" if duration==2 else ("Military partner" if duration==4 else "Surprise attack"))
	var options=[["Prepare on foot",Callable()],["Fight now",fight.bind(g)]]
	var chance=Guards.home_odds(g)
	var risk=""
	if chance:
		risk="\nGuards can handle this raid. Defeat costs up to $%d."%(Guards.LOSS_PER_ATTACKER*g.s.defense["size"])
		options.append(["Delegate to guards   •   %d%% chance"%chance,Guards.hold.bind(g,g.s.defense.raids)])
	g.pause_event(source+"   •   "+g.combat.NAMES[g.s.defense.kind],"%d troops   •   %.1f hours to prepare\n%s\n\nEach hour lasts 24 seconds. Build with B, issue weapons and assign guards. The campaign stays on this week. T starts the battle early."%[g.s.defense["size"],duration,g.combat.intel()]+risk,options)

func fight(g):
	if not preparing(g) or g.ui.pop.visible or g.workbench or g.ui.skills or g.mission or g.race.specialists.card.is_open:return
	g.s.prep=0.
	g.carry=0.
	g.s.defense.due=g.now()
	g.start_home(g.s.defense.kind,int(g.s.defense["size"]))

func frame(g,dt):
	if resolving:return
	checkpoint(g)
	muster(g)
	if not preparing(g) or g.frozen():return
	var work=minf(g.s.prep,dt/SECONDS_PER_HOUR)
	g.s.prep-=work
	prep_clock+=work
	if prep_clock>=.05 or g.s.prep<=0:
		g.build.tick(prep_clock)
		g.s.prepaid=g.s.get("prepaid",0.)+prep_clock
		prep_clock=0.
	if g.s.prep<=0:
		g.s.defense.due=g.now()
		g.start_home(g.s.defense.kind,int(g.s.defense["size"]))
