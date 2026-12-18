extends SceneTree
## Spreadsheet import: the data files load and the game uses them.
## Run: Godot --headless --path . -s res://tests/test_content.gd

const Content = preload("res://scripts/core/content.gd")
const Catalog = preload("res://scripts/build/piece_catalog.gd")
var failures := 0

func _initialize() -> void:
	_check("13 materials, including stone, uranium and alien metal",
		Content.materials().size() == 13 and not Content.find("materials", "stone").is_empty() and not Content.find("materials", "uranium").is_empty() and not Content.find("materials", "alien_metal").is_empty())
	var inv = root.get_node_or_null("Inventory")
	_check("stockpile uses sheet materials (no plastic)", inv != null and inv.MATERIALS.has("gunpowder") and not inv.MATERIALS.has("plastic"))
	var d := Content.weapon("derringer")
	_check("derringer: .38 ammo, scrap 3 + wood 1", d.get("ammo") == ".38" and Content.cost_of(d) == {"scrap_metal": 3, "wood": 1})
	_check("the two guns you can make fire bananas", Content.weapon("hunting_rifle").get("ammo") == "bananas" and Content.weapon("38_revolver").get("ammo") == "bananas")
	_check("weapon duplicates removed", Content.weapons().filter(func(w): return w["id"] == "shovel").size() == 1)
	var n1 := Content.horde_for_night(1)
	_check("night 1 is 15 assault aliens", int(n1.get("total", 0)) == 15 and int(n1["counts"]["assault"]) == 15)
	_check("nights past the table grow by 10 a night (Night 25 = 235)", int(Content.horde_for_night(25).get("total", 0)) == 235)
	_check("final horde has 4 waves", Content.final_horde().get("waves", []).size() == 4)
	_check("bed needs two wood and two cloth in both catalogues", Catalog.get_def("bed").get("cost") == {"wood": 2, "cloth": 2} and Content.cost_of(Content.find("buildings","bed")) == Catalog.get_def("bed").cost)
	_check("workbench costs come from the Buildings tab", Catalog.get_def("workbench").get("cost") == {"scrap_metal": 10, "wood": 5})
	var bad := []
	for p in Catalog.pieces():
		for m in p["cost"]:
			if inv and not inv.MATERIALS.has(m):
				bad.append("%s:%s" % [p["id"], m])
	_check("every piece cost uses a real material %s" % [bad], bad.is_empty())
	print("CONTENT TESTS: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)

func _check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
		print("  FAIL ", label)
