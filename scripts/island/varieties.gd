extends "res://scripts/ui/lab_view.gd"
var economy

func _tip(name: String) -> String:
	var v=Lab.VARIETIES[name]
	var lines=["%s   •   %s"%[name,v.tier],"+$%d per crate   •   Keeps %.1f days"%[Lab.price(name),economy.shelf(s,name)/24.]]
	if Lab.known(s,name): lines.append("Growing now" if name==s.strain else "Click to grow this variety")
	else:
		if not Lab.open(s,name): lines.append("Requires "+", ".join(v.needs))
		lines.append("%d / %d research points"%[Lab.progress(s,name),v.cost])
	return "\n".join(lines)
