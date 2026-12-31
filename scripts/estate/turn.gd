extends RefCounted
## Decisions have no timer. The same economy, daylight, raid and midnight
## signals as the continuous campaign run only at the two turn boundaries.
const TASKS={
	"Build":["Build and stock up","Build"],
	"Hiring":["Organize jobs","Hiring"],
	"Production":["Review the supply chain","Production"],
	"Shipping":["Review contracts","Shipping"],
	"Bids":["Competitive bids","Sealed bids"],
	"Scouts":["Send scouts","Scouts"],
	"Partners":["Help villages","Partners"],
	"Recruiting":["Recruit specialists","Specialists"],
	"Research":["Choose research","Lab"],
	"Defense":["Prepare defenses","Defense"]
}

static func tasks(game):
	var result=[]
	var t=game.t
	for key in TASKS:
		match key:
			"Bids":
				if not t.civic.get("auctions",[]): continue
			"Partners":
				if not game.league.s.villages.any(func(v):return v.seen[0]): continue
			"Recruiting":
				if not game.league.s.heroes.any(game.league.open): continue
			"Scouts":
				if not game.options("Village") and not game.options("Specialist"): continue
		result.append(key)
	return result

static func next(game):
	var seen=game.state.get("reviewed",[])
	for key in tasks(game):
		if key not in seen: return key
	return ""

static func visited(game,page):
	if not game.planning(): return
	if not game.state.has("reviewed"): game.state.reviewed=[]
	for key in TASKS:
		if TASKS[key][1]==page and key not in game.state.reviewed:
			game.state.reviewed.append(key)

static func review(game,key):
	if not game.planning(): return
	if key=="":
		game.open_desk()
		return
	var page=TASKS[key][1]
	if page in ["Scouts","Partners"]: game.open_desk(page)
	else: game.m.campaign.open_tab(page)
	game.m.management.desk.refresh()

static func planning_rows(game):
	var seen=game.state.get("reviewed",[])
	var buttons=[]
	for key in tasks(game):
		var title=TASKS[key][0]
		buttons.append({"text":("✓  " if key in seen else "")+title,"on":key in seen,"do":review.bind(game,key)})
	return [{"band":"Daily decisions   •   %d reviewed"%seen.size()},
		{"buttons":buttons},
		{"say":"T opens the next decision. Revisit any page or end the day when ready. Checkmarks record reviews only.","size":12}]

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
		m.story.say("Night %d   •   %s   •   %d soldiers\n%s"%[clock.day,game.route(clock.day),game.state.order,game.intel(clock.day)],6.)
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
