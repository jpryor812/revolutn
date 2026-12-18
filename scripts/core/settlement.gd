extends RefCounted
## Food and water (docs/food-water-spec.md). Pure rules, no scene, so it's easy to test.
## People are dictionaries: {name, fed_streak_missed, water_streak_missed, ate_can}.

const COOP_PER_DAY := 5
const RANCH_PUMP := 3
const GARDEN_GROWTH := 0.5
const GARDEN_GROWTH_FARMER := 1.0
const LEAVE_CHANCE := 0.25

var food := 5.0            # stored food
var water_sources := RANCH_PUMP
var garden_yield := 0.0
var gardener := false      # someone is assigned to the garden today
var gardener_is_farmer := false
var people: Array = []
var rng := RandomNumberGenerator.new()

func add_person(person_name: String, is_player := false) -> Dictionary:
	var p := {"name": person_name, "player": is_player, "missed_food": 0, "missed_water": 0, "ate_can": false, "drank_river": false}
	people.append(p)
	return p

## Supper at 6pm. Returns {"ate", "drank", "effects": [{person, health, note}], "garden_grew"}.
func supper() -> Dictionary:
	var coop := float(COOP_PER_DAY)
	var garden := floorf(garden_yield) if gardener else 0.0
	var eaters: Array = people.filter(func(p): return not p.ate_can)
	var drinkers: Array = people.filter(func(p): return not p.drank_river)
	# The shortage rotates: whoever went without longest eats or drinks first.
	eaters.sort_custom(func(a, b): return a.missed_food > b.missed_food)
	drinkers.sort_custom(func(a, b): return a.missed_water > b.missed_water)
	var ate := 0
	var fed: Array = []
	for p in eaters:
		if coop >= 1.0:
			coop -= 1.0
		elif food >= 1.0:
			food -= 1.0
		elif garden >= 1.0:
			garden -= 1.0
		else:
			continue
		p.missed_food = 0
		fed.append(p)
		ate += 1
	for p in people:
		if p.ate_can:
			p.missed_food = 0
		elif not fed.has(p):
			p.missed_food += 1
	var water := water_sources
	var drank := 0
	for p in drinkers:
		if water >= 1:
			water -= 1
			p.missed_water = 0
			drank += 1
		else:
			p.missed_water += 1
	for p in people:
		if p.drank_river:
			p.missed_water = 0
	# Leftover chicken food and garden food are stored. Leaving garden food grows the garden.
	var grew := false
	if gardener:
		if garden_yield < 1.0 or garden >= 1.0:
			garden_yield += GARDEN_GROWTH_FARMER if gardener_is_farmer else GARDEN_GROWTH
			grew = true
	food += coop + garden
	var effects: Array = []
	for p in people:
		var hit := 0.0
		var notes: PackedStringArray = []
		if p.missed_water == 2:
			hit += 30.0
			notes.append("parched")
		elif p.missed_water >= 3:
			hit += 40.0
			notes.append("parched")
		elif p.missed_water == 1:
			notes.append("thirsty")
		if p.missed_food >= 3:
			hit += 10.0
			notes.append("starving")
		elif p.missed_food == 2:
			notes.append("starving")
		elif p.missed_food == 1:
			notes.append("hungry")
		if p.drank_river:
			hit += 10.0
			notes.append("river water")
		if hit > 0.0 or not notes.is_empty():
			effects.append({"person": p, "health": hit, "note": ", ".join(notes)})
		p.ate_can = false
		p.drank_river = false
	return {"ate": ate, "drank": drank, "effects": effects, "garden_grew": grew}

## Each morning: settlers (not the player) who went 2+ days without food or water may leave.
func morning_departures() -> Array:
	var gone: Array = []
	for p in people.duplicate():
		if p.player:
			continue
		if (p.missed_food >= 2 or p.missed_water >= 2) and rng.randf() < LEAVE_CHANCE:
			people.erase(p)
			gone.append(p)
	return gone

func population() -> int:
	return people.size()
