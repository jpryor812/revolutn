extends "res://scripts/ui/inventory_screen.gd"
## The original inventory controls and layout, backed by headquarters stock.
## Each weapon has a magazine, and turrets use the same banana supply.

func close() -> void:
	super.close()
	player.fight.g.cursor()

func _input(event: InputEvent) -> void:
	if is_open and event is InputEventKey and not event.physical_keycode:
		event = event.duplicate()
		event.physical_keycode = event.keycode
	super._input(event)

func equip() -> void:
	if tab == 0 and not selected().is_empty() and not selected().get("wanted", false):
		player.fight.select_gun(selected().id == "hunting_rifle")
		refresh()

func rows_for(which: int) -> Array:
	var fight = player.fight
	var game = fight.g
	var out: Array = []
	match which:
		0:
			out = super.rows_for(which)
			for entry in out:
				if not fight.player.armed:
					entry.wanted = true
					entry.color = P.DIM
					entry.tag = "NOT YET YOURS"
				entry.amount = 0 if entry.get("wanted", false) else fight.loaded_rounds(entry.id)
		1:
			for id in ["wood", "stone", "metal"]:
				out.append({"id":id, "name":id.capitalize(), "amount":game.s[id], "color":P.resource(id), "tag":"in stores"})
		2:
			out.append({"id":"bananas", "name":"Bananas", "amount":game.s.ammo, "color":P.GREEN, "tag":"shared"})
		3:
			out.append({"id":"crates", "name":"Banana crates", "amount":game.economy.stored(game.s.econ), "color":P.GREEN, "tag":"in storage"})
	return out

func details_for(which: int, entry: Dictionary) -> Array:
	var fight = player.fight
	var game = fight.g
	match which:
		0:
			var stats: Dictionary = player.stats_for(entry.id)
			var lines: Array = []
			if entry.get("wanted", false):
				var where := "Craft at the office workbench." if entry.id == "38_revolver" else "Build an armory, then craft or buy at the office workbench."
				lines.append(["Where to get it", where])
			else:
				lines.append(["Loaded", "%d / %d" % [entry.amount, stats.magazine]])
			return lines + [["Shared bananas", str(game.s.ammo)], ["Shots a second", "%.1f" % stats.rate],
				["Range", "%d m" % int(stats.range)], ["Reload", "%.1f s" % stats.reload]]
		1:
			return [["In stores", str(entry.amount)], ["Used for", "Construction and repairs"]]
		2:
			return [["Company total", str(entry.amount)], ["Shared by", "You and your turrets"], ["Healing", "Press H to eat a banana."]]
		3:
			return [["In storage", str(entry.amount)], ["Workbench", "Open a crate for %d bananas." % (50 if game.sites("ammo") else 30)]]
	return []
