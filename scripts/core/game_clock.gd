extends Node
## A continuous 24-hour clock. One game hour lasts 40 seconds at normal speed.

signal minute_passed(day: int, minute_of_day: int)
signal hour_reached(day: int, hour: int)
signal day_started(day: int)
signal advanced

const REAL_SECONDS_PER_GAME_MINUTE := 2.0 / 3.0
const DUSK := 20.0
const DAY_START_HOUR := 6

var day := 1
## Minutes since midnight. The date rolls over even during a raid.
var minute := float(DAY_START_HOUR * 60)
var running := true
var speed := 1.0
## The clock won't go past this minute of the day while something still has to be done first
## (INF = no limit). Nobody misses a beat by being slow.
var hold_at := INF

func _process(delta: float) -> void:
	if running:
		advance(delta / REAL_SECONDS_PER_GAME_MINUTE * speed)

## Moves the clock forward by game minutes, firing every minute and hour passed.
func advance(game_minutes: float) -> void:
	var remaining := maxf(0.0,game_minutes)
	while remaining > 0 and not held():
		var before := minute
		minute = minf(minf(floorf(before)+1.0, hold_at), before + remaining)
		if minute<=before: break
		remaining -= minute-before
		for m in range(floori(before)+1,floori(minute)+1):
			minute_passed.emit(day,m)
			if m%60==0: hour_reached.emit(day,(m/60)%24)
		advanced.emit()
		if minute < 1440.0: continue
		minute = 0.0
		day += 1
		day_started.emit(day)

## Jumps forward to an hour today (e.g. 19.5). Never goes backwards.
func skip_to(hour: float) -> void:
	if hour * 60.0 > minute:
		advance(hour * 60.0 - minute)

func held() -> bool:
	return minute >= hold_at

## Explicit dawn skip used in clock tests. Sleeping advances the simulation instead.
func next_day() -> void:
	day += 1
	hold_at = INF
	minute = float(DAY_START_HOUR * 60)
	day_started.emit(day)

func hour() -> float:
	return minute / 60.0

## 0 at night, 1 in full day, blending through dawn (5-7am) and dusk (6:30-8pm).
func daylight() -> float:
	var h := fposmod(hour(), 24.0)
	if h < 5.0 or h >= DUSK:
		return 0.0
	if h < 7.0:
		return smoothstep(5.0, 7.0, h)
	if h > 18.5:
		return 1.0 - smoothstep(18.5, DUSK, h)
	return 1.0

static func format_time(game_minute: float) -> String:
	var m := int(floor(game_minute))
	var h := (m / 60) % 24
	return "%d:%02d %s" % [12 if h % 12 == 0 else h % 12, m % 60, "am" if h < 12 else "pm"]

func label() -> String:
	return "DAY %d  ·  %s" % [day, format_time(minute)]
