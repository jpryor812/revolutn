extends Node
## Local, append-only observations. One stream per new game or load.
## Saves point to a sequence number so a replay forks history without
## deleting the old attempt or counting it twice in the new one.
const Snapshot = preload("res://scripts/playtest/snapshot.gd")
const ROOT = "user://playtests"
const FORMAT = 1
const PERIOD = 5000
var game
var stream: FileAccess
var segment := ""
var seq := 0
var day := 0
var stats := {}
var incoming := {}
var last_tick := 0
var flushed := 0
var timing := 0
var errors
var jobs := {}
var last_page := ""

# Logger callbacks can run on worker threads. Never touch the tree or emit
# messages here. Only keep source locations, never arbitrary message text.
class Issues extends Logger:
	var lock := Mutex.new()
	var counts := {}
	func _log_error(fn:String, file:String, line:int, _code:String, _reason:String, _notify:bool, kind:int, _traces:Array[ScriptBacktrace]) -> void:
		var key = "%d/%s:%d/%s" % [kind,file.get_file(),line,fn]
		lock.lock()
		if counts.size() < 64 or counts.has(key): counts[key] = counts.get(key,0) + 1
		lock.unlock()
	func take():
		lock.lock()
		var result = counts
		counts = {}
		lock.unlock()
		return result

func setup(estate):
	game = estate
	process_mode = Node.PROCESS_MODE_ALWAYS
	var m = game.m
	var t = game.t
	t.happened.connect(_town)
	t.closing_books.connect(_closing_books)
	t.person_changed.connect(_person)
	t.trade.news.connect(_trade)
	t.trade.decision.connect(_trade)
	m.survivor.health.damaged.connect(_damage)
	m.survivor.health.died.connect(_death)
	m.survivor.fired.connect(_fired)
	m.campaign.turrets.discharge.connect(_turret)
	game.damage.repaired.connect(_repair)
	m.management.panel.page_built.connect(_page)

func start(parent := {}):
	stop()
	if DirAccess.make_dir_recursive_absolute(ROOT) != OK:
		_failed()
		return
	# Do not consume the game's RNG, even to name the playtest.
	segment = "%d-%d-%d" % [int(Time.get_unix_time_from_system()*1000000),OS.get_process_id(),Time.get_ticks_usec()]
	var path = ROOT.path_join(segment+".jsonl")
	if FileAccess.file_exists(path):
		_failed()
		return
	stream = FileAccess.open(path, FileAccess.WRITE)
	if not stream:
		_failed()
		return
	errors = Issues.new()
	OS.add_logger(errors)
	seq = 0
	day = game.clock.day
	incoming = {}
	stats = parent.get("stats",{}).duplicate(true)
	last_tick = Time.get_ticks_msec()
	flushed = last_tick
	last_page = ""
	jobs.clear()
	for p in game.t.people: jobs[p.id] = _job(p)
	write("start", {"headless":DisplayServer.get_name()=="headless","format":FORMAT,"segment":segment,"difficulty":game.m.company.front.mode,
		"version":Engine.get_version_info().string,"parent":Snapshot.fields(parent,["segment","seq"])})
	write("resume" if game.m._loaded_save else "morning", Snapshot.planning(game))
	if game.m.town_world.raid.active: write("resume_raid", Snapshot.forces(game))
	flush()

func _failed():
	stream = null
	push_warning("Playtest log unavailable. Gameplay and regular saves remain enabled.")

func stop():
	if errors:
		OS.remove_logger(errors)
		_drain_errors()
		errors = null
	if stream:
		write("stop",stats)
		stream.close()
		stream = null

func _exit_tree():
	stop()

func write(kind, data, event_day = 0):
	if not stream: return
	seq += 1
	var line = {"seq":seq,"time":Time.get_unix_time_from_system(),"day":event_day if event_day else day,"event":kind,"data":data}
	if not stream.store_line(JSON.stringify(line,"",false)): _failed()

func _drain_errors():
	var issues = errors.take()
	if issues: write("issues",issues)

func flush():
	if not stream: return
	if errors: _drain_errors()
	if not stream: return
	stream.flush()
	if stream.get_error() != OK: _failed()
	flushed = Time.get_ticks_msec()

func stamp(data):
	if not stream: return
	flush()
	if stream: data.playtest = {"segment":segment,"seq":seq,"stats":stats.duplicate(true)}

func archive(data):
	if not stream or not data.has("playtest") or day % 5 != 0: return
	var name = "%s-day-%04d.json" % [segment,day]
	var path = ROOT.path_join(name)
	if FileAccess.file_exists(path): return
	var result = preload("res://scripts/core/save_game.gd").write(data,path)
	write("checkpoint",{"file":name,"error":result})
	if result != OK: push_warning("Could not archive playtest checkpoint "+name)
	flush()

func add(key, amount = 1):
	stats[key] = stats.get(key,0) + amount

func _process(_dt):
	if not stream: return
	var now = Time.get_ticks_msec()
	var ms = now-last_tick
	last_tick = now
	if now-flushed >= PERIOD:
		write("pulse",{"cash":game.t.money,"stats":stats,"hp":game.m.survivor.health.health})
		flush()
	var m = game.m
	if not m.exploring or m.background or ms > 5000: return
	var page = ""
	var phase = "planning"
	if m.story.card.is_open:
		phase = "menu"
		page = "Council" if game.visits.active() else "Dialog"
	elif m.management.active:
		page = m.management.panel.page if m.management.panel.is_visible_in_tree() else "Build / map"
		phase = "menu"
	elif get_tree().paused: phase = "paused"
	elif m.town_world.raid.active: phase = "raid"
	elif game.visits.active(): phase = "visit"
	elif m.build_mode.enabled: phase = "construction"
	if page != last_page:
		if page: write("page",{"page":page})
		last_page = page
	if page: add("page_ms/"+page,ms)
	add(phase+"_ms",ms)
	add(phase+"_frames")
	if ms >= 100: add(phase+"_stalls")
	stats[phase+"_worst_ms"] = maxi(ms,stats.get(phase+"_worst_ms",0))

func _page(page, usec):
	if not stream: return
	add("rebuilds/"+page)
	add("rebuild_us/"+page,usec)
	var key = "slowest_us/"+page
	stats[key] = maxi(stats.get(key,0),usec)

func _damage(amount, info):
	if not stream: return
	add("damage",amount)
	add("damage/"+str(info.get("kind","other")),amount)

func _death(_info):
	write("death",stats)
	flush()

func _fired(hit):
	if not stream: return
	add("shots")
	add("weapon/"+str(game.m.survivor.weapon.get("id","unknown")))
	var target = hit.get("collider")
	if is_instance_valid(target) and target.is_in_group("aliens"): add("hits")

func _turret(piece, user, rounds, hit):
	if not stream: return
	var key = "turret/%s/%s/%s/" % [piece.def.base_id,game.m.campaign.turrets.key(piece),user]
	add(key+"shots")
	add(key+"ammo",rounds)
	if hit: add(key+"hits")

func _repair(bill):
	write("repair",bill)

func _job(p):
	return p.job if p.hired else "unassigned"

func _person(id):
	if not stream: return
	var p = game.t.person(id)
	if not p or jobs.get(id) == _job(p): return
	jobs[id] = _job(p)
	write("job",{"id":id,"job":jobs[id]})

# Rollover advances the town before planning opens. Attribute early morning
# shipments and fruit to their actual calendar date.
func _count_event(key, amount = 1, event_day = 0):
	if (event_day if event_day else game.t.day) > day:
		incoming[key] = incoming.get(key,0) + amount
	else:
		add(key,amount)

# Sample during the simulated shift, never at render frequency. A farmer
# waiting for fruit still contributes the growth bonus.
func sample_work():
	if not stream or game.t.alarm: return
	var t = game.t
	var capacity = t.storage_limit()
	if capacity > 0:
		_count_event("storage_samples")
		var used = t.storage_used()
		_count_event("storage_sum_pct",100.0 * used / capacity)
		if used >= capacity: _count_event("storage_full")
	else:
		_count_event("no_storage")
	for p in t.people:
		if not p.hired or p.has("away") or p.arrives > t.day: continue
		_count_event("work/"+p.job+"/"+p.state)

func _town(kind, info):
	if not stream: return
	match kind:
		"harvested": _count_event("harvested",info.count)
		"cart_at_dock": _count_event("cart_arrivals")
		"bonked","walked_out","payday","low_cash","store_hit","planted","hired","crafted":
			_count_event(kind)
			write(kind,Snapshot.fields(info,["id","missing","paid","due","plot","crates","left","bill"]),game.t.day)

func _trade(kind, info):
	if not stream or game.t.trade.projecting: return
	if kind == "rotted":
		_count_event("rotted")
		return
	if kind in ["sailed","landed","paid","failed","accepted","passed","bid","stayed","urgent","offer","upgrade","bid_results"]:
		var date = game.t.day
		if kind == "sailed":
			date = floori(float(info.departure)/1440.) + 1
			_count_event("shipped",info.crates,date)
		elif kind == "bid_results": date = info.day
		if kind == "accepted":
			info = info.duplicate()
			info.expected_cents = game.t.trade.Exchange.expected(game.t,info)
		write("trade/"+kind,info,date)

func begin_turn():
	if not stream: return
	write("end_day",Snapshot.planning(game))
	flush()
	timing = Time.get_ticks_usec()

func raid_start():
	if not stream: return
	stats.simulation_us = Time.get_ticks_usec()-timing
	var snapshot = Snapshot.forces(game)
	snapshot.stats = stats
	write("raid",snapshot)
	flush()
	last_tick = Time.get_ticks_msec()

func raid_end(report):
	if not stream: return
	var m = game.m
	write("defense",{"report":report,"barrage":game.state.get("barrage",{}),"stats":stats,
		"hp":m.survivor.health.health,"ammo":m.survivor.ammo,"buildings":Snapshot.buildings(game)})
	flush()

func siege_end(data):
	if stream: write("siege",Snapshot.fields(data,["kind","hp","time","shots"]))

func _closing_books():
	if not stream: return
	# Read daily counters before Town's midnight reset.
	write("before_close",Snapshot.fields(game.t.civic,["harvest_today","crate_used","crate_waste",
		"crate_received","missed_blooms","crate_opening","crate_transit","dispatch","field_today"]))

func close_turn():
	timing = Time.get_ticks_usec()

func morning():
	if not stream or day == game.clock.day: return
	stats.settlement_us = Time.get_ticks_usec()-timing
	var result = Snapshot.closed(game,day)
	result.stats = stats
	write("closed",result)
	stats = incoming
	incoming = {}
	day = game.clock.day
	last_page = ""
	write("morning",Snapshot.planning(game))
	flush()
	last_tick = Time.get_ticks_msec()
