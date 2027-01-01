extends RefCounted
## Decisions have no timer. The same economy, daylight, raid and midnight
## signals as the continuous campaign run only at the two turn boundaries.
# These keys are the actual journal pages. Both T and the red dots use
# this list. Review-only prompts clear on opening. Live decisions stay
# highlighted until resolved and can be skipped without ending the day.
static func actions(game):
	var pending={}
	if not game.planning(): return pending
	if game.state.get("intro",false):
		var goal=game.Opening.step(game)
		if goal[0]!="Done":
			pending[goal[0]]=goal[2]
			return pending
	var t=game.t
	var c=t.civic
	var league=game.league
	var community=game.m.campaign.community
	var seen=game.state.get("reviewed",[])
	if game.damage.has_damage(): pending.Defense="Repair damaged buildings"
	if not t.storage_limit() and not game.damage.needs_warehouse_repair(): pending.Build="Build a warehouse"
	if t.present().any(func(p):return not p.hired or p.job=="idle"):
		pending.Hiring="Assign available residents"
	elif not t.with_job("scout") and "Hiring" not in seen and (game.options("Village") or game.options("Specialist")):
		pending.Hiring="Assign a scout"
	if game.can_send(): pending.Scouts="Choose a search for each free scout"
	if community.shortages(): pending.Settlement="Resolve shortages"
	if t.storage_limit() and not t.Freight.has_home_driver(t):
		if t.Freight.home_cart(t):
			pending.Hiring="Assign a farmer to enable cart deliveries"
		else:
			pending.Logistics="Connect the warehouse to the dock"
	elif t.storage_limit() and t.storage_free()==0 and "Production" not in seen:
		pending.Production="Review full storage"
	if t.Freight.needs_road(t): pending.Logistics="Connect your partner village"
	elif c.get("routes",{}).values().any(func(r):return r.has("threat") or (r.driver=="" and not t.Freight.automatic(t,r))):
		pending.Logistics="Review freight routes"
	if t.trade.offers:
		pending.Shipping="Review emergency order" if t.trade.offers.any(func(o):return o.get("emergency",false)) else "Review export offers"
	if "Banking" not in seen and preload("res://scripts/estate/finance.gd").overdue(t):
		pending.Banking="Review overdue debt"
	if "Newspaper" not in seen and (game.state.get("paper",{}).get("moves",[]) or c.get("market_wire",{}).get("events",[]).any(func(e):return e.get("printed",-1)==t.day or e.start==t.day)):
		pending.Newspaper="Read market alerts"
	if c.get("auctions",[]).any(func(o):return o.passed_by!=0 and not o.bid_cents):
		pending["Sealed bids"]="Submit competitive bids"
	elif "Sealed bids" not in seen and c.get("bid_history",[]):
		var last=c.bid_history.front()
		if last.day==t.day-1 and last.results.any(func(row):return row.mine>0):
			pending["Sealed bids"]="Review yesterday’s bid results"
	if c.get("proposal",{}) and not c.proposal.seen: pending.Trade="Review a trade proposal"
	for v in league.s.villages:
		if not v.seen[0]: continue
		if (v.owner==-1 and game.possible(v)) or (v.owner==0 and v.trouble) or (v.owner>0 and "Villages" not in seen):
			pending.Villages="Review partner requests"
			break
	if community.arrival(): pending.Specialists="Review a new arrival"
	elif league.to_do() or league.s.heroes.any(func(h):return league.open(h) and h.bids[0]<=0):
		pending.Specialists="Pitch or make an offer"
	if c.get("seed_packages",{}).values().has(true) or ("Lab" not in seen and t.facility("research_bench")):
		pending.Lab="Review research"
	if community.points()>0: pending.Skills="Spend skill points"
	return pending

static func next(game,pending):
	var seen=game.state.get("reviewed",[])
	for page in pending:
		if page not in seen: return page
	return ""

static func visited(game,page):
	if not game.planning(): return
	if not game.state.has("reviewed"): game.state.reviewed=[]
	game.state.reviewed.erase(page)
	game.state.reviewed.append(page)

static func advance(game):
	if not game.planning() or game.m.management.building: return
	if game.Opening.guide(game): return
	var page=next(game,actions(game))
	if page=="":
		prompt(game)
		return
	visited(game,page)
	var office=game.m.management
	if page=="Build":
		office.field.open("Storage","warehouse")
		return
	if page=="Logistics" and game.t.storage_limit() and not game.t.Freight.home_cart(game.t):
		office.field.open("Vehicles","small")
		return
	if page=="Specialists" and not game.m.campaign.community.arrival():
		game.m._open_heroes()
		return
	game.m.campaign.open_tab(page)
	game.m.management.desk.refresh()

static func prompt(game):
	if not game.planning(): return
	if game.m.build_mode.enabled: game.m.build_mode.set_enabled(false)
	if game.m.management.active: game.m.management.leave(true)
	var closing=game.cleared()
	var label="End Day" if closing else "Start Raid"
	var outlook=preload("res://scripts/estate/field_brief.gd").build(game)
	var body=[]
	if not closing:
		body.append({"line":"At risk","value":"%d crates in storage"%game.t.storage_used()})
		body.append({"say":game.Watch.coverage(game)+"   ·   %d guards"%game.t.with_job("guard").size()})
		if game.t.day>3 and game.state.get("pressure",0): body.append({"say":"Company value has drawn extra troops   +%d"%game.state.pressure})
		if game.damage.has_damage(): body.append({"say":game.damage.summary(),"color":Color("a63528")})
	else:
		body.append({"line":"Est. cash at close","value":preload("res://scripts/ui/paper.gd").dollars(outlook.balances[0])})
		if outlook.plan: body.append({"say":outlook.plan})
	body.append({"say":"Tomorrow   ·   "+outlook.lead})
	body.append({"say":outlook.race})
	body.append({"text":label,"do":confirm.bind(game)})
	game.m.story.card.open(func(): return {"title":label,"text":"Settle accounts and begin tomorrow?" if closing else "Defend the flag. You can loot and finish business after combat.","items":body,"close":"Keep planning"})

static func confirm(game):
	game.m.story.card.close()
	end(game)

# Step worker paths and cargo together. At 23:59 DayCycle settles the books
# before midnight, and TownWorld.rollover owns the last minute of that day.
static func progress(game,target):
	var world=game.m.town_world
	var clock=game.clock
	while clock.minute<target:
		var before=clock.minute
		clock.advance(minf(3.,target-before))
		if clock.minute<=before: break
		var passed=clock.minute-world._last_minute
		if passed>0:
			game.t.tick(passed*clock.REAL_SECONDS_PER_GAME_MINUTE,passed)
			world._last_minute=clock.minute
			game.t.minute=clock.minute
			if game.recorder and floori(before/30.) != floori(clock.minute/30.):
				game.recorder.sample_work()

static func end(game):
	var m=game.m
	if not game.planning() or m.management.building or m.story.card.is_open: return
	if game.Opening.guide(game): return
	game.resolving=true
	if m.management.active: m.management.leave(true)
	if m.build_mode.enabled: m.build_mode.set_enabled(false)
	m.updates.close()
	m.day.stop_waiting()
	Engine.time_scale=1.
	var day=game.clock.day
	if game.cleared():
		close(game,day)
		return
	if game.recorder: game.recorder.begin_turn()
	# No time or money advances while defending or collecting loot.
	var n=6 if game.state.get("intro",false) else game.strength(day)
	var side="road" if game.state.get("intro",false) else m.day.approach(day)
	m.day.last_garrison=day
	m.day.raided=true
	m.day.warned=false
	game.muster(n)
	m.town_world.raid.begin({"port":n},false,false,{},{"road":"garrison","dock":"dock_garrison","forest":"forest_garrison"}[side])
	game.resolving=false
	if game.recorder: game.recorder.raid_start()
	m.story.say("Night %d   •   %d troops   •   Protect the plaza flag"%[day,n],4.)

static func close(game,night):
	# Loading a different save cancels any queued close. In continuous saves a
	# live raid could cross midnight, in which case payroll already settled.
	if not game.resolving or game.m.town_world.raid.active: return
	var m=game.m
	if game.recorder: game.recorder.close_turn()
	if game.clock.day==night and game.state.get("closed",0)<night:
		game.Milestones.close_shift(game)
		game.t.daily_harvest()
		progress(game,1439)
		game.clock.advance(1440.-game.clock.minute)
	elif game.clock.day!=night+1:
		return
	progress(game,game.DAWN)
	game.t.civic.awake=0.
	game.t.civic.rest=0
	m.story.sync_fatigue()
	if m.survivor.is_alive():
		m.survivor.health.heal(m.survivor.health.max_health)
		m.survivor._push_hud()
	m.town_world.sync()
	game.resolving=false
	if game.recorder: game.recorder.morning()
	if not m.company.front.lost and m.survivor.is_alive() and not m.story.card.is_open:
		game.Review.show_day(game)
