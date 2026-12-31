extends RefCounted
## Decisions have no timer. The same economy, daylight, raid and midnight
## signals as the continuous campaign run only at the two turn boundaries.
# These keys are the actual journal pages. Both T and the red dots use
# this list. Review-only prompts clear on opening. Live decisions stay
# highlighted until resolved and can be skipped without ending the day.
static func actions(game):
	var pending={}
	if not game.planning(): return pending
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
			pending.Production="Connect the warehouse to the dock"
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
	if not pending.has("Defense") and not league.won and ("Defense" not in seen or game.m.company.front.state.held):
		pending.Defense=game.forecast()
	return pending

static func next(game,pending):
	var seen=game.state.get("reviewed",[])
	for page in pending:
		if page not in seen: return page
	# Rotate unresolved decisions, even if a menu was opened manually.
	for page in seen:
		if page in pending: return page
	return ""

static func visited(game,page):
	if not game.planning(): return
	if not game.state.has("reviewed"): game.state.reviewed=[]
	game.state.reviewed.erase(page)
	game.state.reviewed.append(page)

static func advance(game):
	if not game.planning() or game.m.management.building: return
	var page=next(game,actions(game))
	if page=="":
		game.m.campaign.journal_map()
		game.m.management.message("All caught up. End Day when ready.")
		return
	if page=="Skills": visited(game,page)
	game.m.campaign.open_tab(page)
	game.m.management.desk.refresh()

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

static func end(game):
	var m=game.m
	if not game.planning() or m.management.building or m.story.card.is_open: return
	game.resolving=true
	if m.management.active: m.management.leave(true)
	if m.build_mode.enabled: m.build_mode.set_enabled(false)
	m.updates.close() # Keep yesterday’s report off the live combat HUD.
	m.day.stop_waiting()
	Engine.time_scale=1.
	var clock=game.clock
	# The player has already seen the route and strength while planning.
	clock.hold_at=INF
	m.day.warned=true
	progress(game,game.RAID-1)
	clock.advance(maxf(.01,game.RAID-clock.minute))
	m.town_world.advance_books()
	m.town_world.sync()
	if m.town_world.raid.active:
		game.resolving=false
		var heading="MAJOR OFFENSIVE" if game.major(clock.day) else "Night %d"%clock.day
		var orders=game.siege.summary() if game.siege.pending() else "Protect the plaza flag"
		m.story.say("%s   •   %d troops\n%s   •   %s"%[heading,game.state.order,game.route(clock.day),orders],5.)
	else:
		m.day.warned=false
		close(game,clock.day)

static func close(game,night):
	# Loading a different save cancels any queued close. In continuous saves a
	# live raid could cross midnight, in which case payroll already settled.
	if not game.resolving or game.m.town_world.raid.active: return
	var m=game.m
	if game.clock.day==night and game.state.get("closed",0)<night:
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
	if not m.company.front.lost and m.survivor.is_alive() and not m.story.card.is_open:
		game.open_ledger()
