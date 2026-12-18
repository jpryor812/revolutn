extends RefCounted
## Game content imported from the design spreadsheet (data/content/*.json).
## Regenerate with `python3 tools/data/import_sheet.py`; never edit the JSON by hand.

const DIR := "res://data/content/"

static var _cache: Dictionary = {}


static func table(name: String):
	if not _cache.has(name):
		var path := DIR + name + ".json"
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if parsed == null:
			push_error("Missing or invalid content file %s; run tools/data/import_sheet.py" % path)
			parsed = []
		_cache[name] = parsed
	return _cache[name]


static func find(name: String, id: String) -> Dictionary:
	for row in table(name):
		if row.get("id", "") == id:
			return row
	return {}


static func materials() -> Array: return table("materials")
static func weapons() -> Array: return table("weapons")
static func buildings() -> Array: return table("buildings")
static func aliens() -> Array: return table("aliens")
static func weapon(id: String) -> Dictionary: return find("weapons", id)
static func building(id: String) -> Dictionary: return find("buildings", id)
static func alien(id: String) -> Dictionary: return find("aliens", id)


## Sheet costs come in as floats from JSON; game code wants ints.
static func cost_of(row: Dictionary, key := "cost") -> Dictionary:
	var out := {}
	var source = row.get(key, {})
	if typeof(source) == TYPE_DICTIONARY:
		for k in source:
			out[String(k)] = int(source[k])
	return out


## Regular night attack for a given night number: {total, counts: {alien_id: n}}.
## The sheet's last row is the final horde; nights past the last regular row repeat it
## until a rule for later nights is decided (see data/content/import_report.md).
const GROWTH_PER_NIGHT := 10

static func horde_for_night(night: int) -> Dictionary:
	var nights: Array = table("hordes").get("nights", [])
	if nights.is_empty():
		return {}
	var regular := nights.slice(0, nights.size() - 1)
	for row in regular:
		if int(row["night"]) == night:
			return row
	if night <= int(regular[-1]["night"]):
		return regular[0]
	# After the sheet's last night: +10 aliens a night, same mix (docs/daily-clock-spec.md).
	var last: Dictionary = regular[-1]
	var extra := night - int(last["night"])
	var total := int(last["total"]) + GROWTH_PER_NIGHT * extra
	var counts := {}
	var given := 0
	var kinds: Array = last["counts"].keys()
	for kind in kinds:
		counts[kind] = int(floor(float(last["counts"][kind]) * total / float(last["total"])))
		given += counts[kind]
	var k := 0
	while given < total:
		counts[kinds[k % kinds.size()]] += 1
		given += 1
		k += 1
	return {"night": night, "total": total, "counts": counts, "note": "Grown from Night %d" % int(last["night"])}


static func final_horde() -> Dictionary:
	return table("hordes").get("final_horde", {})


static func clear_cache() -> void:
	_cache.clear()
