extends "res://scripts/ui/lab_view.gd"
## Keep the original tree, with estate progress and storage rules.
var town

func _subtitle(fruit:String,_v:Dictionary,known:bool,_open:bool,_growing:String) -> String:
	if known:return "Ready to plant"
	if not town.g.power("botanist"):return "%d d base"%(20+10*Lab.VARIETIES[fruit].row)
	return "%.1f d left"%town.remaining_days(fruit) if town.desk.points.get(fruit,0.)>0 else "%d days"%town.research_days(fruit)

func _tip(fruit:String) -> String:
	if Lab.known(s,fruit):return fruit+"   •   Click to plan a ten-tree grove."
	var spec=Lab.VARIETIES[fruit]
	var text="%s   •   %d base days"%( [fruit,20+10*spec.row] )
	if town.g.power("botanist"):text+="\n%.2f days left with this team"%town.remaining_days(fruit)
	return text+("\nClick to research." if Lab.open(s,fruit) else "\nRequires "+", ".join(spec.needs))
