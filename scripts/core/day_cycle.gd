extends Node
## Wages settle at 23:59. The clock rolls over at midnight without moving the player.

signal announce(message: String, seconds: float)
signal bugle(count: int)          ## dust on the north road: about 15 minutes to go
signal payday                     ## close the books at 23:59
signal morning(day: int)

const GameClock = preload("res://scripts/core/game_clock.gd")
const CombatData = preload("res://scripts/combat/combat_data.gd")
const START_HOUR := 6.0           # you step off the ship
const PAYDAY := 1439
const HOME_RADIUS := 190.0        # the village, its road and the dock
const WAIT_SPEED := 6.0
const MARCH_MINUTES := 9.0        # from forming up to the bridge
const FIRST_WALK := 12.0          # Six real seconds from the north road to the farm.

var clock: Node
var player: Node3D
var home := Vector3.ZERO
var world: Node3D                 # scripts/town/town_world.gd
var waiting := false
var sim_until := INF
var sim_target := ""
const SIM_SPEED := 16.0

func simulating() -> bool:
	return sim_until != INF

func event_target(rows:Array) -> Dictionary:
	if home_defense() and not world.main.company.competition.won:
		return world.main.estate.fast_target()
	var start:float=clock.day*1440.+clock.minute
	var next:float=clock.day*1440.+PAYDAY+(1440 if clock.minute>=PAYDAY else 0)
	var title:="11:59 pm accounts"
	if world and world.town.civic.get("bay","")=="home" and not world.town.trade.open_contracts().is_empty():
		return {"at":next,"name":"11:59 pm • first export"}
	for row in rows:
		if row.get("pending",false): continue
		var due:=floorf(start)+float(row.left)
		# Leave preparation time before village fights and departures.
		if due-15. < next:
			next=due-15.
			title=String(row.title).trim_suffix(" in")
	return {"at":next,"name":title}

func unsafe_to_sim() -> bool:
	if not player.is_alive() or clock.held() or (warned and not home_defense()) or world.raid.active: return true
	var main=world.main
	if main.build_mode.enabled or main.management.building or main.story.card.is_open or main.inventory_screen.is_open: return true
	if player.focus and player.focus.active: return true
	for enemy in main.director.alive:
		if is_instance_valid(enemy) and enemy.is_alive() and enemy.global_position.distance_to(player.global_position)<60.: return true
	return false

func toggle_sim() -> void:
	if home_defense():
		world.main.estate.next_task()
		return
	if waiting:
		stop_waiting()
		return
	var main=world.main
	var event:=event_target(main.campaign.community.timers())
	if unsafe_to_sim() or event.at<=clock.day*1440.+clock.minute:
		announce.emit("Stay at normal speed • Event imminent, busy or in danger",3.)
		return
	sim_until=event.at
	sim_target=event.name
	waiting=true
	main.fast_forward=false
	if main.management.active: main.management.set_speed(SIM_SPEED)
	else: Engine.time_scale=SIM_SPEED
	announce.emit("16×   •   "+sim_target+"   •   T to stop",3.)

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

var river_seed:=randi()
var last_rush:=-1
var last_garrison:=0
## Scouts in the prologue, then the first garrison on day 4
## and one every third day after. River rushes only start after the first garrison.
const SECOND_DAY:=2
const SECOND_SIZE:=8
const FIRST_GARRISON:=4
var second_done:=false

func second_pending() -> bool:
	return first_due==-2 and not second_done

func second_day() -> int:
	return maxi(maxi(SECOND_DAY,clock.day),int(world.town.civic.get("second_day",0)) if world else 0)

func release_prologue() -> void:
	# Preserve a full warning if the first receipt lands after the evening bugle.
	second_done=true
	if garrison_day()==clock.day and clock.minute>=1350.: last_garrison=clock.day

## What you know about the next attack, from the orders taken off soldiers (0 nothing, 1 the
## follow-up attack, 2 the garrison).
func intel() -> int:
	return int(world.town.civic.get("intel",0)) if world else 2

func company() -> Node:
	return world.main.get("company") if world and world.get("main") else null

func home_defense() -> bool:
	return world != null and world.town.civic.has("estate")

func garrison_day() -> int:
	if home_defense(): return maxi(clock.day,last_garrison+1)
	var due=maxi(clock.day, maxi(FIRST_GARRISON,last_garrison+1))
	return due+posmod(FIRST_GARRISON-due,3)

## The same as a ticking clock for the corner of the screen (countdowns.gd), or {} if you don't know.
func prologue() -> bool:
	return not home_defense() and world!=null and world.town.civic.get("bay","race")!="race"

func troops_due() -> Dictionary:
	if prologue():return {}
	if company() and company().competition.won or world==null or world.raid.active: return {}
	if home_defense(): return {} # No turn countdown. The watch shows the approach.
	if second_pending():
		return {"title":"Troops return in","left":ceili((second_day()-clock.day)*1440+1380-clock.minute)}
	if first_due!=-2: return {}
	if is_river(): return {"title":"River attack in","left":ceili(raid_minute()-clock.minute)}
	return {"title":"Dock raid in" if dock_wave(garrison_day()) else "Road raid in","left":ceili((garrison_day()-clock.day)*1440+1380-clock.minute)}

## "" until you've read their orders. Then the follow-up attack, then the garrison.
func countdown() -> String:
	if prologue():return ""
	if company() and company().competition.won: return "Free republic"
	if world and world.raid.active and world.raid.get("garrison"): return "Garrison attacking"
	if home_defense(): return world.main.estate.forecast()
	if second_pending():
		var soon:=maxi(0,ceili((second_day()-clock.day)*1440+1380-clock.minute))
		return "Troops return in %dh %dm"%[soon/60,soon%60]
	if first_due!=-2: return ""
	var left:=maxi(0,ceili((garrison_day()-clock.day)*1440+1380-clock.minute))
	return ("Dock raid in %dd %dh %dm" if dock_wave(garrison_day()) else "Road raid in %dd %dh %dm")%[left/1440,(left/60)%24,left%60]

# A private draw for each night keeps forecasts independent of combat RNG,
# menu refreshes and saves. The exploration calendar still alternates.
func approach(day:int) -> String:
	if not home_defense(): return "dock" if posmod(river_seed+int((day-FIRST_GARRISON)/3.),2)==1 else "road"
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash("village/%d/night/%d"%[river_seed,day])
	return ["road","road","dock","forest"][rng.randi_range(0,3)]

func dock_wave(day:int) -> bool:
	return approach(day)=="dock"

func river_times(week:int) -> Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=river_seed+week
	var nights:=[]
	var events_at:=[]
	for day in range(week*7+1,week*7+8):
		if day>=FIRST_GARRISON and (day-FIRST_GARRISON)%3!=0: nights.append(day)
	for j in mini(nights.size(),rng.randi_range(1,2)):
		var day:int=nights.pop_at(rng.randi_range(0,nights.size()-1))
		events_at.append((day-1)*1440+rng.randi_range(1200,1400))
	events_at.sort()
	return events_at

func river_time(week:int) -> int:
	var start:int=(clock.day-1)*1440
	for stamp in river_times(week):
		if stamp>=start and stamp>last_rush: return stamp
	return 2147483647

func river_week() -> int:
	var week:int=(clock.day-1)/7
	if river_time(week)==2147483647: week+=1
	return week

func skirmish_size() -> int:
	return 4+posmod(river_seed+river_time(river_week()),5)

func is_river() -> bool:
	if home_defense(): return false
	return first_due==-2 and last_garrison>0 and river_time(river_week())<(garrison_day()-1)*1440+1380

func raid_minute() -> float:
	if first_due==-2 and prologue(): return INF
	if first_due!=-2: return first_due if first_due>=0 and not raided else INF
	if second_pending(): return (second_day()-clock.day)*1440+1380
	if is_river(): return river_time(river_week())-(clock.day-1)*1440
	return (garrison_day()-clock.day)*1440+1380

func night_pending() -> bool:
	return false

func imminent() -> bool:
	return warned

func next_march() -> float:
	return raid_minute()

func bugle_minute() -> float:
	if home_defense(): return raid_minute()-world.main.estate.warning_minutes()
	return raid_minute()-(15 if first_due>=0 else 30)

func _dispatch() -> void:
	if not events or world==null or clock.minute<bugle_minute(): return
	var co:=company()
	if co and (co.front.lost or co.competition.won): return
	var river:=is_river()
	var second:=second_pending()
	var n:int=6 if first_due>=0 else (SECOND_SIZE if second else (skirmish_size() if river else int(co.front.strength(clock.day)) if co else world.town.raid_size()))
	if not warned:
		warned=true
		if co: co.s.raid_north=false
		bugle.emit(n)
	if clock.minute<raid_minute() or world.raid.active: return
	if home_defense(): world.main.estate.muster(n)
	warned=false
	raided=true
	if first_due==-2:
		if second:
			second_done=true
			if garrison_day()==clock.day: last_garrison=clock.day
		elif river: last_rush=river_time(river_week())
		else: last_garrison=clock.day
	if not co:
		world.raid.start(n)
		return
	var kind:="river" if river else ("second" if second else "tutorial")
	if first_due==-2 and not river and not second:
		kind={"road":"garrison","dock":"dock_garrison","forest":"forest_garrison"}[approach(clock.day)]
	world.raid.begin({"port":n},false,false,{},kind)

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
	if simulating():
		var current:float=clock.day*1440.+clock.minute
		if current>=sim_until or unsafe_to_sim() or Engine.time_scale!=SIM_SPEED:
			var target:=sim_target
			stop_waiting()
			announce.emit("Normal speed   •   "+target,3.)
		return
	if waiting and (not player.is_alive() or clock.held() or clock.minute >= _wait_until or (world and world.raid.active)):
		stop_waiting()

func _on_minute(_day: int, m: int) -> void:
	if not events or world == null:
		return
	if m==PAYDAY and not paid:
		# Finish receipts on the old date even if this frame crosses midnight.
		if world.has_method("advance_books"): world.advance_books()
		paid=true
		payday.emit()

func _rollover(number: int) -> void:
	if raided and first_due>=0: first_due = -2.0
	elif first_due >= 1440: first_due -= 1440
	if first_due!=-2: warned = false
	night_done=false
	night_warned=false
	raided = false
	if events and world and not paid: payday.emit()
	paid = false
	if world and world.has_method("rollover"): world.rollover()
	if not simulating(): stop_waiting()
	morning.emit(number)

func next_day() -> void:
	clock.next_day()

# ---------------------------------------------------------------- waiting (T)

## What waiting would wait for: [minute, what], or [] when there's nothing to wait for.
func next_event() -> Array:
	var now: float = clock.minute
	if not events or raid_minute() == INF:
		return []
	if not paid and PAYDAY<bugle_minute(): return [PAYDAY,"wages at 11:59 pm"]
	if next_march()<=1440 and (warned or not is_river()): return [next_march() if warned else bugle_minute(),"the raid"]
	return [1440.0,"midnight"]

func can_wait() -> bool:
	return not waiting and not clock.held() and player.is_alive() and not next_event().is_empty() \
		and not (world and world.raid.active) \
		and Vector2(player.global_position.x - home.x, player.global_position.z - home.z).length() <= HOME_RADIUS

func start_waiting() -> bool:
	if home_defense(): return false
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
		if simulating():
			sim_until=INF
			sim_target=""
			if world.main.management.active:
				world.main.management.set_speed(1.)
				return
		Engine.time_scale = 1.0

func save_state() -> Dictionary:
	return {"second":second_done,"seed":river_seed,"rush":last_rush,"garrison":last_garrison,"night_done":night_done,"night_warned":night_warned,"continuous":true,"first_due":first_due, "day": clock.day, "minute": clock.minute, "warned": warned, "raided": raided, "paid": paid}

func load_state(s: Dictionary) -> void:
	stop_waiting()
	river_seed=int(s.get("seed",river_seed))
	last_rush=int(s.get("rush",-1))
	last_garrison=int(s.get("garrison",0))
	second_done=bool(s.get("second",last_garrison>0 or int(s.get("day",1))>SECOND_DAY))
	night_done=s.get("night_done",false)
	night_warned=s.get("night_warned",false)
	first_due = float(s.get("first_due",-1))
	clock.day = int(s.get("day", 1))
	if clock.day > 1 and not s.get("continuous",false): first_due = -2.0
	clock.minute = float(s.get("minute", START_HOUR * 60.0))
	warned = bool(s.get("warned", false))
	raided = bool(s.get("raided", false))
	paid = clock.minute >= PAYDAY
