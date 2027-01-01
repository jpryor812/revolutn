extends CanvasLayer
## Project the same simulation markers into the walking and management cameras.
const VL = preload("res://scripts/world/village_layout.gd")
var game: Node
var canvas := Control.new()
var cam: Camera3D
var font := ThemeDB.fallback_font
var taken: Array[Rect2] = []

func setup(campaign: Node) -> void:
	game = campaign
	layer = 7
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(paint)

func _process(_dt: float) -> void:
	canvas.queue_redraw()

func marker(at: Vector3, words: String, color := Color.WHITE, kind := "") -> void:
	if cam.is_position_behind(at): return
	if game.main.management.active:
		if not game.main.management.chart.known(at): return
	elif cam.global_position.distance_squared_to(at) > 42*42: return
	var p := cam.unproject_position(at).round()
	if not Rect2(Vector2.ZERO,canvas.size).has_point(p): return
	if kind == "crate":
		p.y -= 20
		canvas.draw_rect(Rect2(p-Vector2(30,13),Vector2(60,26)),Color("0a352c"))
		canvas.draw_rect(Rect2(p-Vector2(30,13),Vector2(60,26)),color,false,2.0)
		canvas.draw_colored_polygon(PackedVector2Array([p+Vector2(-8,12),p+Vector2(0,21),p+Vector2(8,12)]),color)
	var width:=maxf(52,font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x)
	var cell := Rect2(p-Vector2(width*.5,10),Vector2(width,20))
	if taken.any(func(q): return q.intersects(cell)): return
	taken.append(cell)
	if kind == "ripe":
		var check := PackedVector2Array([p+Vector2(-8,0),p+Vector2(-2,6),p+Vector2(10,-7)])
		canvas.draw_polyline(check,Color("0a352c"),7,true)
		canvas.draw_polyline(check,Color("83ff67"),4,true)
		if not " " in words: return
		words=words.left(words.rfind(" "))
		p.y-=21
	var start := p + Vector2(-font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x*.5,5)
	canvas.draw_string_outline(font,start,words,HORIZONTAL_ALIGNMENT_LEFT,-1,15,5,Color("102925"))
	canvas.draw_string(font,start,words,HORIZONTAL_ALIGNMENT_LEFT,-1,15,color)

func paint() -> void:
	var main: Node = game.main
	if not main.exploring or main.photo_mode or main.story.card.is_open or main.inventory_screen.is_open: return
	cam = get_viewport().get_camera_3d()
	if cam == null: return
	taken.clear()
	var co: Node = main.company
	if co and co.s.invited:
		if co.at_north():
			for i in co.north.people.size():
				var p: Dictionary=co.north.people[i]
				if p.job=="logger":
					var remaining:=ceili(240.-float(co.s.timber.get(p.id,0.)))
					marker(co.bodies[i].global_position+Vector3.UP*2.6,"Wood %d:%02d"%[remaining/60,remaining%60])
			for key in co.north.towers:
				var wait:=maxi(0,ceili(co.s.tower_crop.get(str(key),0.)-co.now()))
				marker(co.scene.point(co.VL.RL.CENTER+co.north.towers[key].tree)+Vector3.UP*3.5,"%d:%02d"%[wait/60,wait%60],Color.WHITE,"ripe" if wait==0 else "")
			marker(co.scene.loc(co.Road.LEADER)+Vector3.UP*2.6,"Luz",Color("ffda60"))
			for i in 12:
				if co.s.grove[i]<0: continue
				var left:=maxi(0,ceili(co.s.grove[i]-co.now()))
				marker(co.scene.loc(co.Road.plot(i))+Vector3.UP*4,"%d:%02d"%[left/60,left%60], Color.WHITE,"ripe" if left==0 else "")
	var town: RefCounted = game.town
	var gold := Color("ffdd61")
	if main.standalone and main.estate.planning():
		for obj in main.estate.damage.repairs():
			marker(obj.global_position+Vector3.UP*3.5,"REPAIR  •  %s  %d%%"%[obj.def.name,roundi(100.*obj.health/obj.max_health)],gold)
	for crate in town.crates_at("loose"):
		var spot := VL.at(crate.pos)
		spot.y = float(crate.get("y",spot.y))+.84
		marker(spot,"Red" if crate.get("red",false) else "Gold" if crate.get("gold",false) else "Crate",gold,"crate")
	for q in town.plants():
		var at := VL.at(q.pos)
		at.y = float(q.get("y",at.y)) + float(q.get("canopy",1.0)) + .32
		if main.standalone:
			if q.get("bloom_day",0)>town.day: marker(at,"Blooms tomorrow",gold)
			continue
		var left := ceili(town.minutes_left(q))
		var label := "%d:%02d" % [left/60,left%60]
		if main.survivor.global_position.distance_to(at)<12:
			label=(q.get("strain","") if q.get("strain","")!="" else "Gros Michel")+"  "+label
		marker(at,label,Color.WHITE,"ripe" if q.stage == 3 else "")
	for p in town.present():
		if not game.world.bodies.has(p.id): continue
		var at: Vector3 = game.world.bodies[p.id].global_position + Vector3.UP*2.5
		if not main.standalone and p.job in ["logger","miner"] and p.hired:
			var minutes := ceili(town.lumber_left(p))
			marker(at,("Wood " if p.job=="logger" else "Ore ")+"%d:%02d" % [minutes/60,minutes%60])
		elif not main.standalone and not p.task.is_empty() and not p.moving and p.state in ["planting","tending","harvesting","lifting","loading","stowing"]:
			marker(at,"%ds" % ceili(p.task.left))
		elif game.request_for(p.id) != "" and not main.management.active:
			marker(at,"!",gold)
	if not game.c.accepted: marker(VL.at(VL.ELDER)+Vector3.UP*2.6,"!",gold)
	var keys: Array = town.towers.keys()
	keys.sort()
	for key in keys:
		if main.management.active:
			marker(VL.at(town.towers[key].pos)+Vector3.UP*5.0, "Tower %d" % (keys.find(key)+1),gold)
		if main.standalone: continue
		var tree: Vector2 = town.towers[key].tree
		var left := ceili(game.fruit_left(key))
		marker(VL.at(tree)+Vector3.UP*3.5,"%d:%02d" % [left/60,left%60],Color.WHITE,"ripe" if left==0 else "")
	for bag in game.c.drops:
		var spot=VL.at(Vector2(bag.x,bag.z),game.world._terrain.ground_height)
		if bag.has("deck_height"):spot.y=bag.deck_height
		marker(spot+Vector3.UP*.6,"Army orders" if not main.standalone and (bag.has("orders") or bag.has("next_attack")) else "Loot",gold)
	if town.cart.state in ["out","home","unloading"]:
		var left := float(town.road_length()) - float(town.cart.s) if town.cart.state == "out" else float(town.cart.s) / 1.25
		var speed: float = float(town.data().cart.speed) * (1.0+.12*(town.level(town.person(town.cart.driver),"shipper")-1)) if town.cart.driver != "" else 0.0
		var label := "%ds" % ceili(left/speed) if speed > 0 else "Waiting"
		if town.cart.state=="unloading": label = "Unloading"
		marker(game.world.cart_node.global_position+Vector3.UP*3,label)

