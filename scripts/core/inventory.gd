extends Node
## Settlement stockpile of crafting materials. Registered as the `Inventory` autoload.

signal changed

const Content = preload("res://scripts/core/content.gd")

## Material ids and names come from the spreadsheet's Materials tab (data/content/materials.json).
var MATERIALS: Dictionary = {}


## Day 1 starts nearly empty: the wood, stone and metal for defenses come from scrapping
## the fallen windmill, the caved-in well and the torn barn roof.
const STARTING := {"wood": 6, "scrap_metal": 4, "cloth": 4, "leather": 2}

func _init() -> void:
	for m in Content.materials():
		MATERIALS[String(m["id"])] = String(m["name"])
	if MATERIALS.is_empty():
		push_error("No materials loaded; run tools/data/import_sheet.py")

var counts: Dictionary = {}

func _ready() -> void:
	reset()

func reset() -> void:
	for id in MATERIALS:
		counts[id] = int(STARTING.get(id, 0))
	changed.emit()

func set_counts(values: Dictionary) -> void:
	for id in MATERIALS:
		counts[id] = int(values.get(id, 0))
	changed.emit()

func count(id: String) -> int:
	return int(counts.get(id, 0))

func add(id: String, amount: int) -> void:
	if not MATERIALS.has(id):
		push_warning("Unknown material id: %s" % id)
	counts[id] = count(id) + amount
	changed.emit()

func can_afford(cost: Dictionary) -> bool:
	for id in cost:
		if count(id) < int(cost[id]):
			return false
	return true

func missing(cost: Dictionary) -> Dictionary:
	var short := {}
	for id in cost:
		var gap := int(cost[id]) - count(id)
		if gap > 0:
			short[id] = gap
	return short

func spend(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	for id in cost:
		counts[id] = count(id) - int(cost[id])
	changed.emit()
	return true

func refund(amounts: Dictionary) -> void:
	for id in amounts:
		counts[id] = count(id) + int(amounts[id])
	changed.emit()

func display_name(id: String) -> String:
	return MATERIALS.get(id, id.capitalize())

## A piece's price: dollars (if any) then materials.
func price_text(def: Dictionary) -> String:
	var words := format_cost(def.get("cost", {}))
	var parts: Dictionary = def.get("parts", {})
	if not parts.is_empty():
		words = parts_text(parts) + ("" if words == "nothing" else ", " + words)
	if int(def.get("price", 0)) <= 0: return words
	return "$%d" % int(def.price) if words == "nothing" else "$%d, %s" % [int(def.price), words]

## Salvaged parts kept in the town's books: {"gear": 3, "crystal": 2} → "3 gears, 2 crystals".
func parts_text(parts: Dictionary) -> String:
	var bits: PackedStringArray = []
	for id in parts:
		var n := int(parts[id])
		bits.append("%d %s%s" % [n, id, "" if n == 1 else "s"])
	return ", ".join(bits)

func format_cost(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for id in cost:
		if int(cost[id]) > 0:
			parts.append("%d %s" % [int(cost[id]), display_name(id)])
	return "nothing" if parts.is_empty() else ", ".join(parts)
