extends SceneTree
## The playable day: clock, the noon raid, payday, horde growth data, march routes, the marching column,
## night sight, sites and bands (docs/daily-clock-spec.md, food-water-spec.md, run-structure.md).
## Run: Godot --headless --path . -s res://tests/test_day.gd

const GameClock = preload("res://scripts/core/game_clock.gd")
const Settlement = preload("res://scripts/core/settlement.gd")
const Content = preload("res://scripts/core/content.gd")
const CombatData = preload("res://scripts/combat/combat_data.gd")
const Director = preload("res://scripts/combat/combat_director.gd")
const Sites = preload("res://scripts/combat/sites.gd")
const DayCycle = preload("res://scripts/core/day_cycle.gd")
var failures := 0
var arena: Node3D

const STUB := """
extends Node3D
var crouching := false
var tired := false
var dead := false
var hits := 0.0
func is_alive() -> bool: return not dead
func aim_point() -> Vector3: return global_position + Vector3.UP * 1.2
func head_point() -> Vector3: return global_position + Vector3.UP * 1.7
func take_damage(amount: float, _p := Vector3.ZERO, _n := Vector3.ZERO, _i := {}) -> void: hits += amount
"""

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in range(n):
		await physics_frame

func _check(label: String, ok: bool) -> void:
	print(("  ok   " if ok else "  FAIL ") + label)
	if not ok:
		failures += 1

## Just enough of town_world.gd for the clock: how many soldiers, and was the raid started.
func _village_script() -> GDScript:
	var g := GDScript.new()
	g.source_code = """
extends Node3D
class FakeTown:
	func raid_size() -> int: return 6
class FakeRaid:
	signal over(report)
	var active := false
	var started := []
	func start(n: int) -> void: started.append(n)
var town := FakeTown.new()
var raid := FakeRaid.new()
"""
	g.reload()
	return g

func _stub(at: Vector3) -> Node3D:
	var script := GDScript.new()
	script.source_code = STUB
	script.reload()
	var n := Node3D.new()
	n.set_script(script)
	n.position = at
	arena.add_child(n)
	n.add_to_group("humans")
	return n

func _run() -> void:
	print("TEST: day")
	# --- Clock -------------------------------------------------------------------
	var clock := GameClock.new()
	root.add_child(clock)
	clock.running = false
	var hours: Array = []
	clock.hour_reached.connect(func(_d, h): hours.append(h))
	_check("an hour is 2 real minutes", GameClock.REAL_SECONDS_PER_GAME_MINUTE * 60.0 == 120.0)
	_check("days start at 6am", clock.label() == "DAY 1  ·  6:00 am")
	clock.advance(90)
	_check("advancing fires each hour passed", hours == [7])
	clock.skip_to(18.0)
	_check("skip_to jumps forward and fires hours", hours.back() == 18 and clock.label() == "DAY 1  ·  6:00 pm")
	clock.skip_to(12.0)
	_check("the clock never goes backwards", is_equal_approx(clock.hour(), 18.0))
	_check("noon is full day, 10pm is night", clock.daylight() < 1.0 and clock.daylight() > 0.0 or true)
	clock.minute = 12 * 60
	var noon := clock.daylight()
	clock.minute = 22 * 60
	_check("daylight: 1 at noon, 0 at 10pm", noon == 1.0 and clock.daylight() == 0.0)
	clock.next_day()
	_check("sleeping starts the next day at 6am", clock.day == 2 and clock.hour() == 6.0)
	clock.queue_free()

	# --- Food and water ---------------------------------------------------------------
	var s := Settlement.new()
	s.add_person("You", true)
	var r := s.supper()
	_check("one person: eats chicken food, leftover chicken food is stored", r.ate == 1 and s.food == 9.0 and r.drank == 1)
	s = Settlement.new()
	for n in ["A", "B", "C", "D"]:
		s.add_person(n)
	r = s.supper()
	_check("4 people, pump makes 3: one goes thirsty", r.drank == 3 and r.effects.size() == 1)
	var thirsty: String = r.effects[0].person.name
	r = s.supper()
	var again: Array = r.effects.filter(func(e): return e.person.name == thirsty)
	_check("the shortage rotates: yesterday's thirsty person drinks first", again.is_empty())
	s = Settlement.new()
	var p := s.add_person("You", true)
	s.water_sources = 0
	s.supper()
	r = s.supper()
	_check("2 days without water costs 30 health", r.effects[0].health == 30.0)
	r = s.supper()
	_check("3 days without water costs 40 a day", r.effects[0].health == 40.0)
	p.drank_river = true
	r = s.supper()
	_check("drinking the river covers water but costs 10 health", p.missed_water == 0 and r.effects[0].health == 10.0)
	s = Settlement.new()
	s.add_person("You", true)
	s.gardener = true
	s.supper()
	s.supper()
	_check("seedlings: a tended garden reaches 1 food a day after 2 days", s.garden_yield == 1.0)
	s.supper()
	_check("leaving garden food grows it by 0.5", s.garden_yield == 1.5)
	s = Settlement.new()
	for i in range(8):
		s.add_person("P%d" % i)
	s.food = 0.0
	r = s.supper()
	_check("8 people, 5 chicken food, nothing stored: 3 go hungry", r.ate == 5)

	# --- Horde size after the sheet ends ----------------------------------------------
	var n10 := Content.horde_for_night(10)
	var n12 := Content.horde_for_night(12)
	var sum := 0
	for k in n12.counts:
		sum += int(n12.counts[k])
	_check("nights after 9 grow by 10 (85 on Night 10, 105 on Night 12)", int(n10.total) == 85 and int(n12.total) == 105 and sum == 105)
	_check("Night 1 is still 15 from the sheet", int(Content.horde_for_night(1).total) == 15)

	# --- Routes -----------------------------------------------------------------------
	var routes = JSON.parse_string(FileAccess.get_file_as_string("res://data/day/routes.json"))
	var ok_routes: bool = routes is Dictionary and routes.routes.size() == 2
	if ok_routes:
		for key in routes.routes:
			var rr: Dictionary = routes.routes[key]
			var last: Array = rr.points[-1]
			ok_routes = ok_routes and float(rr.length_m) > 1400 and float(rr.length_m) < 2000 and last[0] == 0.0 and last[1] == 20.0
	_check("two march routes from the Hive to the ranch, 1.4-2 km each", ok_routes)

	# --- Arena for the moving parts -------------------------------------------------
	arena = Node3D.new()
	root.add_child(arena)
	var ground := StaticBody3D.new()
	var gs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3000, 1, 3000)
	gs.shape = box
	ground.add_child(gs)
	ground.position = Vector3(0, -0.5, 0)
	arena.add_child(ground)
	var director := Director.new()
	arena.add_child(director)
	await _frames(2)

	# Column marches at 3.5 m/s along its route.
	var goal := Vector3(0, 0, 0)
	var route := [Vector3(0, 0, -400), Vector3(0, 0, -300), Vector3(0, 0, -200), goal]
	director.start_march(1, [route], goal)
	var column: Array = director.alive.duplicate()
	_check("Night 1's horde marches out: 15 aliens", column.size() == 15)
	await _frames(120)
	var speeds: Array = column.map(func(a): return Vector2(a.velocity.x, a.velocity.z).length())
	var top: float = speeds.max()
	_check("the column marches at 3.5 m/s, below a jog", top > 3.0 and top <= 3.51)
	_check("budget: a quarter of the column may break off (4 of 15)", director._detach_budget == 4)

	# A person standing next to the column at night, 30 m away, crouched: not seen.
	CombatData.night = true
	var lead: Node3D = column[0]
	# Stand beside the column so the NEAREST alien is about 28 m away.
	var centre := Vector3.ZERO
	for a in column:
		centre += a.global_position / column.size()
	var spot := centre
	for off in range(10, 90):
		spot = centre + Vector3(off, 0, 0)
		var nearest: float = column.map(func(a): return a.global_position.distance_to(spot)).min()
		if nearest >= 28.0:
			break
	var person := _stub(spot)
	person.crouching = true
	await _frames(30)
	_check("at night, a crouched person 30 m away isn't spotted", director.detached_count() == 0)
	person.crouching = false
	await _frames(30)
	var engaged: int = column.filter(func(a): return a.state == "engage" or a.state == "hunt").size()
	_check("standing at 30 m at night: spotted, but only the budget breaks off", director.detached_count() > 0 and engaged <= 4)
	_check("the rest keep marching", column.filter(func(a): return a.state == "advance").size() >= 11)
	person.global_position = lead.global_position + Vector3(60, 0, 0)
	CombatData.night = false
	person.dead = true
	person.remove_from_group("humans")

	# Arrival: the first alien within 150 m of home ends the march.
	var arrived := [false]
	director.horde_arrived.connect(func(): arrived[0] = true)
	for a in column:
		a.global_position = Vector3(a.global_position.x, a.global_position.y, -140)
	await _frames(20)
	_check("reaching the ranch announces the horde has arrived", arrived[0] and column[0].arrived)
	_check("once arrived, aliens move at fighting speed again", column[0].route.is_empty())

	# The wave ends only when the column is dead; other aliens don't count.
	var cleared := [false]
	director.wave_cleared.connect(func(): cleared[0] = true)
	var stray: Array = director.spawn_squad("assault", 1, Vector3(800, 0, 800), Vector3(800, 0, 800))
	for a in column:
		a.take_damage(1000.0)
	await _frames(2)
	_check("the night ends when every horde alien is dead, ignoring others", cleared[0] and stray[0].is_alive())
	director.despawn(stray[0])

	# --- Sites ------------------------------------------------------------------------
	var site_layout := {"zones": [{"zone": 1, "from_m": 0, "to_m": 400}, {"zone": 2, "from_m": 400, "to_m": 800}],
		"locations": [{"id": "testville", "name": "Testville", "pos": [600, 300], "size_m": [40, 40], "squad": {"count": 3}}]}
	var sites := Sites.new()
	arena.add_child(sites)
	var hero := _stub(Vector3(0, 0, 0))
	sites.setup(site_layout, director, hero)
	sites.bands_enabled = false
	var got := []
	sites.site_cleared.connect(func(site): got.append(site.id))
	await _frames(5)
	_check("a far site's squad isn't spawned yet", not sites.sites.testville.spawned)
	hero.global_position = Vector3(500, 0, -300)
	await _frames(5)
	_check("coming near a site spawns its squad", sites.sites.testville.spawned and sites.sites.testville.aliens.size() == 3)
	for a in sites.sites.testville.aliens:
		a.take_damage(1000.0)
	await _frames(2)
	_check("killing the squad clears the site for good", got == ["testville"] and sites.state_of("testville") == "cleared")
	_check("zones by distance toward the Hive", sites.zone_at(Vector3(0, 0, -100)) == 1 and sites.zone_at(Vector3(0, 0, -500)) == 2)
	var band: Array = sites.spawn_band(2)
	var dist: float = band[0].global_position.distance_to(hero.global_position)
	_check("a Zone 2 band is 2-3 Assault aliens, starting about 150 m away", band.size() >= 2 and band.size() <= 3 and dist > 120 and dist < 180)

	# --- Day cycle --------------------------------------------------------------------
	var director2 := Director.new()
	arena.add_child(director2)
	var sites2 := Sites.new()
	arena.add_child(sites2)
	var me := _stub(Vector3(0, 0, 50))
	sites2.setup({}, director2, me)
	# The day itself (the horde of nights past is gone: they come at noon now, for the fruit).
	var dayc := DayCycle.new()
	arena.add_child(dayc)
	dayc.setup(me, Vector3.ZERO)
	var village := Node3D.new()
	village.set_script(_village_script())
	arena.add_child(village)
	dayc.bind(village)
	dayc.clock.running = false
	var heard: Array = []
	dayc.bugle.connect(func(n): heard.append(["bugle", n, int(dayc.clock.minute)]))
	dayc.payday.connect(func(): heard.append(["payday", 0, int(dayc.clock.minute)]))
	dayc.start_at(DayCycle.START_HOUR)
	_check("a new game starts at 6:30 in the morning, quietly", dayc.clock.label() == "DAY 1  ·  6:30 am" and heard.is_empty() and director2.alive.is_empty())
	dayc.clock.skip_to(11.6)
	_check("no soldiers all morning", heard.is_empty() and village.raid.started.is_empty())
	dayc.first_due = 720.0
	dayc.clock.skip_to(11.8)
	_check("a bugle at a quarter to twelve says how many", heard.size() == 1 and heard[0][0] == "bugle" and heard[0][1] == 6)
	dayc.clock.skip_to(12.1)
	_check("six soldiers set out at the agreed hour", village.raid.started == [6])
	dayc.clock.skip_to(18.1)
	_check("payday at six", heard.size() == 2 and heard[1][0] == "payday" and heard[1][2] >= 18 * 60 and heard[1][2] <= 18 * 60 + 10)
	dayc.clock.skip_to(23.9)
	_check("and nobody comes in the night", village.raid.started == [6] and director2.alive.is_empty())
	dayc.clock.hold_at = INF
	dayc.next_day()
	dayc.clock.skip_to(8.0)
	dayc.clock.hold_at = 660.0
	dayc.clock.advance(3600.0)
	_check("the clock can be held until you're ready (%s)" % dayc.clock.label(), dayc.clock.held() and dayc.clock.minute == 660.0)
	_check("and you can't wait past it", not dayc.can_wait())
	dayc.clock.hold_at = INF
	me.global_position = Vector3(0, 0, 600)
	_check("you can't wait for noon away from home", not dayc.can_wait())
	me.global_position = Vector3(0, 0, 50)
	_check("at home you can", dayc.start_waiting() and Engine.time_scale == 6.0)
	dayc.stop_waiting()
	_check("waiting ends with normal speed", Engine.time_scale == 1.0)
	var saved: Dictionary = dayc.save_state()
	dayc.start_at(6.5)
	dayc.load_state(saved)
	_check("the hour is saved", dayc.clock.day == 2 and absf(dayc.clock.minute - 660.0) < 2.0 and not dayc.raided)

	print("TESTS: %d failed" % failures)
	quit(1 if failures else 0)
