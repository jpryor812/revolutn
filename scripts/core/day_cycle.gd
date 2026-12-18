extends Node
## Wages settle at six. The clock rolls over at midnight without moving the player.

signal announce(message: String, seconds: float)
signal bugle(count: int)          ## dust on the north road: about 15 minutes to go
signal payday                     ## 6pm: the books
signal morning(day: int)

const GameClock = preload("res://scripts/core/game_clock.gd")
const CombatData = preload("res://scripts/combat/combat_data.gd")
const START_HOUR := 6.5           # you step off the ship
const PAYDAY := 18 * 60
const HOME_RADIUS := 190.0        # the village, its road and the dock
const WAIT_SPEED := 6.0
const MARCH_MINUTES := 9.0        # from forming up to the bridge
const FIRST_WALK := 12.0          # Six real seconds from the north road to the farm.

var clock: Node
var player: Node3D
var home := Vector3.ZERO
var world: Node3D                 # scripts/town/town_world.gd
var waiting := false
var first_due := -1.0
var warned := false
var night_warned:=false
var night_done:=false
var raided := false               # today's raid has set out
var paid := false
## Off for --no-day, tests and free play: no raids, no payday.
var events := true
var _wait_until := 0.0

func setup(who: Node3D, village_centre: Vector3) -> void:
	player = who
	home = village_centre
	clock = GameClock.new()
	clock.name = "Clock"
	add_child(clock)
	clock.minute_passed.connect(_on_minute)
	clock.advanced.connect(_dispatch)
	clock.day_started.connect(_rollover)

func bind(town_world: Node3D) -> void:
	world = town_world
	world.raid.over.connect(func(_r): if waiting: stop_waiting())

func raid_minute() -> float:
	if first_due != -2.0:
		return first_due if first_due >= 0 else INF
	return float(preload("res://scripts/town/town.gd").data().raid.hour) * 60.0 - MARCH_MINUTES

func company() -> Node:
	return world.main.get("company") if world and world.get("main") else null

func night_pending() -> bool:
	return raided and first_due==-2. and not night_done and company()!=null and not company().front.plan(clock.day,true).is_empty()

func imminent() -> bool:
	return (warned and not raided) or (night_warned and not night_done)

func next_march() -> float:
	if night_pending(): return float(company().front.rules.night_hour)*60.
	return raid_minute()

func bugle_minute() -> float:
	if not company(): return raid_minute()-(15. if first_due>=0 else 6.)
	var g: Dictionary=company().front.rules
	return next_march()-float(g.scout_minutes if first_due>=0 else g.warning_minutes)

func _dispatch() -> void:
	if not events or world==null or (raided and not night_pending()): return
	var night:=night_pending()
	var march:=next_march()
	if clock.minute<bugle_minute(): return
	var co:=company()
	if co and (co.front.lost or co.competition.won): return
	if not imminent():
		if night: night_warned=true
		else: warned=true
		if co: co.s.raid_north=co.front.day_plan().has("ridge")
		bugle.emit(co.next_size() if co else world.town.raid_size())
	if clock.minute>=march and not world.raid.active:
		var targets: Dictionary=co.front.day_plan() if co else {}
		if night: night_done=true
		else: raided=true
		if co: world.raid.begin(targets)
		else: world.raid.start(world.town.raid_size())

## Sets the clock without running through what happens in between.
func start_at(hour: float) -> void:
	clock.minute = hour * 60.0
	warned = clock.minute >= bugle_minute()
	raided = clock.minute > raid_minute()
	paid = clock.minute >= PAYDAY

func _process(_delta: float) -> void:
	if clock == null:
		return
	CombatData.night = clock.daylight() < .25
	if waiting and (not player.is_alive() or clock.held() or clock.minute >= _wait_until or (world and world.raid.active)):
		stop_waiting()

func _on_minute(_day: int, m: int) -> void:
	if not events or world == null:
		return
	if not paid and m >= PAYDAY:
		paid = true
		payday.emit()

func _rollover(number: int) -> void:
	if raided: first_due = -2.0
	elif first_due >= 1440: first_due -= 1440
	warned = false
	night_done=false
	night_warned=false
	raided = false
	paid = false
	if world and world.has_method("rollover"): world.rollover()
	stop_waiting()
	morning.emit(number)

func next_day() -> void:
	clock.next_day()

# ---------------------------------------------------------------- waiting (T)

## What waiting would wait for: [minute, what], or [] when there's nothing to wait for.
func next_event() -> Array:
	var now: float = clock.minute
	if not events or raid_minute() == INF:
		return []
	if not raided and not (company() and company().competition.won):
		return [bugle_minute() if not warned else raid_minute(), "the raid"]
	if not paid:
		return [PAYDAY, "wages at 6 pm"]
	if night_pending(): return [next_march() if night_warned else bugle_minute(),"night raid"]
	return [1440.0,"midnight"]

func can_wait() -> bool:
	return not waiting and not clock.held() and player.is_alive() and not next_event().is_empty() \
		and not (world and world.raid.active) \
		and Vector2(player.global_position.x - home.x, player.global_position.z - home.z).length() <= HOME_RADIUS

func start_waiting() -> bool:
	if not can_wait():
		return false
	var next := next_event()
	waiting = true
	_wait_until = next[0]
	Engine.time_scale = WAIT_SPEED
	announce.emit("Waiting for %s...  (T to stop)" % next[1], 3.0)
	return true

func stop_waiting() -> void:
	if waiting:
		waiting = false
		Engine.time_scale = 1.0

func save_state() -> Dictionary:
	return {"night_done":night_done,"night_warned":night_warned,"continuous":true,"first_due":first_due, "day": clock.day, "minute": clock.minute, "warned": warned, "raided": raided, "paid": paid}

func load_state(s: Dictionary) -> void:
	stop_waiting()
	night_done=s.get("night_done",false)
	night_warned=s.get("night_warned",false)
	first_due = float(s.get("first_due",-1))
	clock.day = int(s.get("day", 1))
	if clock.day > 1 and not s.get("continuous",false): first_due = -2.0
	clock.minute = float(s.get("minute", START_HOUR * 60.0))
	warned = bool(s.get("warned", false))
	raided = bool(s.get("raided", false))
	paid = bool(s.get("paid", false))
