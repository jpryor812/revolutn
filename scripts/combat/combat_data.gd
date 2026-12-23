extends RefCounted
## Loads data/combat/combatants.json once.

const PATH := "res://data/combat/combatants.json"
static var _data: Dictionary = {}
## True between dusk and dawn: aliens see less far (docs/daily-clock-spec.md).
static var night := false

static func data() -> Dictionary:
	if _data.is_empty():
		var text := FileAccess.get_file_as_string(PATH)
		var parsed = JSON.parse_string(text)
		_data = parsed if parsed is Dictionary else {}
	return _data

static func human(id: String = "default") -> Dictionary:
	return data().get("humans", {}).get(id, {})

static func alien(id: String) -> Dictionary:
	return data().get("aliens", {}).get(id, {})

static func fall() -> Dictionary:
	return data().get("fall_damage", {"safe_speed": 12.0, "per_mps": 1.5})

## Interpolates a [[distance, chance], ...] table.
static func chance_at(table: Array, distance: float) -> float:
	if table.is_empty():
		return 0.0
	if distance <= float(table[0][0]):
		return float(table[0][1])
	for i in range(1, table.size()):
		var a: Array = table[i - 1]
		var b: Array = table[i]
		if distance <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), (distance - float(a[0])) / (float(b[0]) - float(a[0])))
	return float(table[-1][1])
