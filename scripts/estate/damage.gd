extends RefCounted
## The grid owns the pieces. Their existing hits_left save field is the only
## condition record. Even a zero-HP piece keeps its slot until rebuilt or sold.
const P=preload("res://scripts/overhead/production.gd")
const Catalog=preload("res://scripts/build/piece_catalog.gd")
const MATERIALS={"wood":"wood","scrap_metal":"metal","stone":"stone"}
signal repaired(bill: Dictionary)
var game

func setup(estate):
	game=estate

func buildings() -> Array:
	var available=[]
	for piece in game.m.build_grid.furniture.values():
		if piece.track_damage and piece.health>0 and not piece.is_queued_for_deletion():
			available.append(piece)
	return available

func targets() -> Array[Vector3]:
	var points:Array[Vector3]=[]
	for obj in buildings(): points.append(obj.global_position)
	return points

func efficiency(piece) -> float:
	return piece.efficiency()

# A hit to an outside wall counts even when the origin is several metres from
# the impact. Check each oriented footprint instead of charging every collider.
func hit(at:Vector3,radius:float,power:float) -> int:
	if radius<=0 or power<=0 or not game.t.civic.has("estate") or game.visits.active(): return 0
	var n=0
	var reduction=.75 if game.state.get("reinforced",false) else 1.
	for obj in game.m.build_grid.all_pieces():
		if not obj.track_damage or obj.health<=0 or obj.is_queued_for_deletion(): continue
		var point=obj.to_local(at)
		var bounds=Catalog.shape_bounds(obj.def.shape).expand(Vector3.ZERO)
		var dist=point.distance_to(point.clamp(bounds.position,bounds.end))
		if dist>=radius: continue
		var loss=obj.max_health*power*.01*reduction*(1.-dist/radius)
		if obj.is_turret(): loss=maxf(1.,roundf(loss))
		obj.health=maxf(0.,obj.health-loss)
		if obj.is_turret(): obj.show_turret()
		n+=1
	if n: refresh()
	return n

func refresh():
	game.m.build_grid.recompute_shelter()
	game.m.campaign.community.allocate()

func has_damage() -> bool:
	for obj in game.m.build_grid.all_pieces():
		if damaged(obj): return true
	return false

func needs_warehouse_repair() -> bool:
	for obj in game.m.build_grid.furniture.values():
		if damaged(obj) and obj.def.base_id in Catalog.STORE_SIZES and not efficiency(obj): return true
	return false

func damaged(obj) -> bool:
	return is_instance_valid(obj) and not obj.is_queued_for_deletion() and obj.track_damage and obj.health<obj.max_health

func repairs() -> Array:
	var work=game.m.build_grid.all_pieces().filter(damaged)
	work.sort_custom(func(a,b):return a.damage_fraction()>b.damage_fraction())
	return work

func quote(pieces) -> Dictionary:
	var bill={}
	for obj in pieces:
		if not damaged(obj): continue
		var cost=obj.repair_cost()
		for id in cost: bill[id]=bill.get(id,0)+cost[id]
	return bill

func repair(obj) -> bool:
	if not damaged(obj): return false
	return restore([obj])

func repair_all() -> bool:
	return restore(repairs())

func restore(work) -> bool:
	if not game.planning() or work.is_empty(): return false
	var bill=quote(work)
	if not bill or not game.t.stock.spend(bill): return false
	for obj in work:
		obj.health=obj.max_health
		obj.show_turret()
	repaired.emit(bill)
	refresh()
	return true

func materials(bill) -> String:
	var words=[]
	for id in MATERIALS:
		if bill.get(id,0): words.append("%d %s"%[bill[id],MATERIALS[id]])
	return ", ".join(words)

func summary() -> String:
	var work=repairs()
	if not work: return ""
	var idle=work.filter(func(obj):return not efficiency(obj)).size()
	return "%d damaged, %d offline   •   %s"%[work.size(),idle,materials(quote(work))]

func label(obj) -> String:
	if obj.health<=0: return "Ruins"
	if not efficiency(obj): return "Offline"
	return "%d%% output"%roundi(efficiency(obj)*100.)

func open_materials():
	var panel=game.m.management.panel
	panel.open("Materials")

func rows() -> Array:
	var work=repairs()
	if not work: return []
	var stock=game.t.stock
	var total=quote(work)
	var lines=[{"band":"REPAIRS    /    %d damaged"%work.size()},
		{"say":"At 75% health, output drops to 75%. At 50% it halves. At 25% operations stop. Rebuild ruins in place."},
		{"line":"On hand","value":"%d wood, %d metal, %d stone"%[stock.count("wood"),stock.count("scrap_metal"),stock.count("stone")]}]
	if not stock.can_afford(total):
		lines.append({"row":"Short "+materials(stock.missing(total)),"buttons":[P.action("Buy materials",open_materials)]})
	if work.size()>1:
		lines.append({"row":materials(total),"buttons":[P.action("Repair all",repair_all,false,not game.planning() or not stock.can_afford(total))]})
	for obj in work:
		var cost=obj.repair_cost()
		var hp=ceili(100.*obj.health/obj.max_health)
		var pos=Vector2(obj.global_position.x,obj.global_position.z)-game.VL.RL.CENTER
		var where="%d%s %d%s"%[absi(roundi(pos.x)),"E" if pos.x>=0 else "W",absi(roundi(pos.y)),"S" if pos.y>=0 else "N"]
		lines.append({"line":obj.display_name()+"   •   "+where,"value":"%d%% HP   •   %s"%[hp,label(obj)]})
		var title="Rebuild" if not obj.health else "Repair"
		var tip="Need "+materials(stock.missing(cost)) if not stock.can_afford(cost) else "Restore to full condition"
		lines.append({"row":materials(cost),"buttons":[P.action(title,repair.bind(obj),false,not game.planning() or not stock.can_afford(cost),tip)]})
	return lines
