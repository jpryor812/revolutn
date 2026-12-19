extends Control
## The world map (M), after the notebook sketch: four company settlements in the corners
## (yours top-left), sixteen villages joined by jungle paths, the General's palace in the middle
## with a diamond of four villages around it, and specialists' tiny outposts off the paths. Clouds cover
## everything you haven't explored. Places that exist in the 3D world (your capital, San Plátano,
## the two council villages and the three outposts on the north road) uncover as you find them;
## the rest of the republic stays under cloud for now.
const Paper = preload("res://scripts/ui/paper.gd")
var game: Node             ## competition.gd
var on_village: Callable   ## (k) open a council village's page
var on_north: Callable     ## open San Plátano
var _hover := -1
var _jungle := false       ## showing the real jungle at full size instead of the republic

const OWNER_INK := [Color("1f5b3d"), Color("a5402d"), Color("2f5d8f"), Color("7d4596")]
const CORNERS := [Vector2(0.07, 0.11), Vector2(0.93, 0.11), Vector2(0.07, 0.89), Vector2(0.93, 0.89)]
const PALACE := Vector2(0.5, 0.5)
## Villages: [position, name, what it is in the game]. "north" = San Plátano, "v0"/"v1" = council villages.
const VILLAGES := [
	[Vector2(0.28, 0.10), "San Plátano", "v2"], [Vector2(0.50, 0.17), "Piedra Alta", ""], [Vector2(0.72, 0.10), "Agua Clara", ""],
	[Vector2(0.09, 0.33), "Santa Esperanza", "v0"], [Vector2(0.17, 0.50), "Las Brisas", "v1"], [Vector2(0.09, 0.67), "Tres Palmas", "v3"],
	[Vector2(0.91, 0.33), "La Ceiba", ""], [Vector2(0.83, 0.50), "Monte Verde", ""], [Vector2(0.91, 0.67), "El Mango", ""],
	[Vector2(0.28, 0.90), "Los Cocos", ""], [Vector2(0.50, 0.83), "Río Dulce", ""], [Vector2(0.72, 0.90), "Valle de Oro", ""],
	[Vector2(0.50, 0.33), "San Racimo", ""], [Vector2(0.35, 0.50), "Las Hojas", ""], [Vector2(0.65, 0.50), "Puerto Sol", ""],
	[Vector2(0.50, 0.67), "El Tallo", ""]]
## Paths between places: corner c<n> or village index.
const PATHS := [["c0", 0], [0, 1], [1, 2], [2, "c1"], ["c0", 3], [3, 4], [4, 5], [5, "c2"],
	["c1", 6], [6, 7], [7, 8], [8, "c3"], ["c2", 9], [9, 10], [10, 11], [11, "c3"],
	[1, 12], [4, 13], [7, 14], [10, 15], [12, 13], [13, 15], [15, 14], [14, 12],
	[12, "p"], [13, "p"], [14, "p"], [15, "p"]]
## Specialist outposts: one house and a well off the paths. The first three are the north-road posts.
const OUTPOSTS := [Vector2(0.20, 0.21), Vector2(0.27, 0.36), Vector2(0.39, 0.25),
	Vector2(0.63, 0.27), Vector2(0.75, 0.39), Vector2(0.26, 0.74), Vector2(0.77, 0.77), Vector2(0.60, 0.74)]

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(760, 440)
	clip_contents = true
	_jungle = game != null and not game.co.main.expedition.rings().is_empty()   # something to look for

func _p(v: Vector2) -> Vector2:
	return Vector2(14, 10) + v * (size - Vector2(28, 20))

func _end(key) -> Vector2:
	if key is String:
		if key == "p": return PALACE
		return CORNERS[int(String(key).substr(1))]
	return VILLAGES[int(key)][0]

## Is village `k` uncovered on the map?
func known(k: int) -> bool:
	if not game.active: return false
	match String(VILLAGES[k][2]):
		"north": return game.co.s.get("discovered", false) or game.co.s.signed
		"v0", "v1", "v2", "v3":
			var v: Dictionary = game.s.villages[int(String(VILLAGES[k][2]).substr(1))]
			return v.seen[0] or v.owner >= 0
	return false

func owner(k: int) -> int:
	if not game.active: return -1
	match String(VILLAGES[k][2]):
		"north": return 0 if game.co.s.signed and not game.co.front.occupied else -1
		"v0", "v1", "v2", "v3": return int(game.s.villages[int(String(VILLAGES[k][2]).substr(1))].owner)
	return -1

func _post_known(k: int) -> bool:
	return k < 3 and game.visited(k)

func _clear_spots() -> Array:
	var out := [CORNERS[0]]
	for k in VILLAGES.size():
		if known(k): out.append(VILLAGES[k][0])
	for k in OUTPOSTS.size():
		if _post_known(k): out.append(OUTPOSTS[k])
	return out

func _status(k: int) -> String:
	var kind := String(VILLAGES[k][2])
	if kind == "north":
		if game.co.front.occupied: return "Occupied by the General's soldiers"
		return "Your chartered village" if game.co.s.signed else "Found. Talk to the mayor about a charter"
	var v: Dictionary = game.s.villages[int(kind.substr(1))]
	if v.owner == 0: return "Your co-operative village"
	if v.owner > 0: return "Won by " + game.firm(int(v.owner))
	if v.owner == -2: return "Independent"
	return "Click for requests and defense"

func _corner() -> Rect2:
	return Rect2(size.x - 190, 10, 180, 30) if _jungle else Rect2(size.x - 167, 8, 158, 197)

## The jungle around you as it really lies, north up, with the yellow search circles.
func _draw_jungle() -> void:
	var font: Font = Paper.plate()
	var main = game.co.main
	var ex = main.expedition
	var here: Vector2 = game.co.here
	var home := Vector2(0, 12)
	var rings: Array = ex.rings()
	var box := Rect2(home, Vector2.ZERO).expand(here)
	for ring in rings: box = box.merge(Rect2(ring.at - Vector2.ONE * ring.r, Vector2.ONE * ring.r * 2.0))
	box = box.grow(45.0)
	var zoom := clampf(minf(size.x / box.size.x, size.y / box.size.y), 0.3, 1.6)
	var mid := box.get_center()
	var to := func(p: Vector2) -> Vector2: return size * 0.5 + (p - mid) * zoom
	draw_rect(Rect2(Vector2.ZERO, size), Color("5c9a48"))
	for p in main.hud.minimap._painted:
		draw_texture_rect(p[0], Rect2(to.call(p[1].position), p[1].size * zoom), false)
	for ring in rings:
		var c: Vector2 = to.call(ring.at)
		draw_circle(c, ring.r * zoom, Color(1, .84, .1, .34))
		draw_arc(c, ring.r * zoom, 0, TAU, 96, Color("ffd21f"), 5.0, true)
	for ring in rings: _tag(font, to.call(ring.at), "FIND " + String(ring.get("short", ring.for)))   # over every circle
	draw_rect(Rect2(to.call(home) - Vector2(9, 9), Vector2(18, 18)), OWNER_INK[0])
	_tag(font, to.call(home) + Vector2(0, 24), "HOME")
	for k in game.s.villages.size():
		var v: Dictionary = game.s.villages[k]
		if not v.seen[0]: continue
		var c: Vector2 = to.call(game.place(k + 3))
		draw_circle(c, 7.0, Color("f4ecd2"))
		draw_arc(c, 7.0, 0, TAU, 24, Paper.INK, 1.5, true)
		_tag(font, c + Vector2(0, 20), String(v.name))
	for i in ex.camps.size():
		if ex.camps[i].clear or not ex.camps[i].seen: continue
		draw_circle(to.call(ex.at(ex.camps[i])), 6.0, Color("e86448"))
	var me: Vector2 = to.call(here)
	draw_circle(me, 8.0, Color(0, 0, 0, .7))
	draw_circle(me, 6.0, Color.WHITE)
	_tag(font, me + Vector2(0, -14), "YOU")
	draw_string(font, Vector2(14, 26), "N ↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	draw_rect(_corner(), Color("173e38"))
	draw_string(font, _corner().position + Vector2(0, 20), "Map of the republic", HORIZONTAL_ALIGNMENT_CENTER, _corner().size.x, 13, Color.WHITE)
	draw_rect(Rect2(Vector2.ZERO, size), Paper.NAVY, false, 2.0)

func _tag(font: Font, at: Vector2, words: String) -> void:
	var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string_outline(font, at - Vector2(w * .5, -4), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 6, Color(0, 0, 0, .75))
	draw_string(font, at - Vector2(w * .5, -4), words, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _corner().has_point(e.position):
		_jungle = not _jungle
		_hover = -1
		tooltip_text = ""
		queue_redraw()
		accept_event()
		return
	if _jungle: return
	if e is InputEventMouseMotion:
		var h := -1
		for k in VILLAGES.size():
			if _p(VILLAGES[k][0]).distance_to(e.position) < 16.0: h = k
		var tip := ""
		if h >= 0: tip = (String(VILLAGES[h][1]) + "\n" + _status(h)) if known(h) else "Unexplored. Clouds cover this part of the jungle."
		elif _p(PALACE).distance_to(e.position) < 26.0: tip = "The Presidential Palace\nGeneral Bombardón's seat. Rush it and take it to win the game."
		else:
			for c in 4:
				if _p(CORNERS[c]).distance_to(e.position) < 24.0:
					tip = "Settlement %d   •   %s%s" % [c + 1, game.firm(c), "  (you)" if c == 0 else "\nA rival company's base"]
			for k in OUTPOSTS.size():
				if _p(OUTPOSTS[k]).distance_to(e.position) < 12.0:
					tip = ("Specialist outpost   •   " + game.POSTS[k] + "\nA house and a well off the path. Specialists wait here.") if _post_known(k) else "Unexplored. A specialist might be hiding out here."
		tooltip_text = tip
		if h != _hover:
			_hover = h
			queue_redraw()
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and _hover >= 0 and known(_hover):
		var kind := String(VILLAGES[_hover][2])
		if kind == "north" and on_north.is_valid(): on_north.call()
		elif kind.begins_with("v") and on_village.is_valid(): on_village.call(int(kind.substr(1)))
		accept_event()

func _hut(c: Vector2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(-6, 0), c + Vector2(6, 0), c + Vector2(6, -6), c + Vector2(0, -11), c + Vector2(-6, -6)]), col)
	draw_circle(c + Vector2(10, -2), 3.0, Color("6a8fa0"))   # the well

func _draw() -> void:
	if _jungle:
		_draw_jungle()
		return
	var font: Font = Paper.plate()
	draw_rect(Rect2(Vector2.ZERO, size), Color("e6d8b0"))
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in 70:   # jungle canopy
		var at := Vector2(r.randf(), r.randf())
		draw_circle(_p(at), r.randf_range(10, 26), Color(0.35, 0.52, 0.3, 0.22))
	for path in PATHS:   # paths
		var a := _p(_end(path[0]))
		var b := _p(_end(path[1]))
		var n := int(a.distance_to(b) / 8.0)
		for k in n:
			if k % 2 == 0: draw_line(a.lerp(b, float(k) / n), a.lerp(b, float(k + 1) / n), Color("8a6a3c"), 2.0)
	for k in OUTPOSTS.size():
		_hut(_p(OUTPOSTS[k]), Color("7a5a33"))
	for k in VILLAGES.size():
		var c := _p(VILLAGES[k][0])
		var o := owner(k)
		draw_circle(c, 11.0, Color("f4ecd2"))
		draw_arc(c, 11.0, 0, TAU, 24, OWNER_INK[o] if o >= 0 else Color("6b5a32"), 3.0 if o >= 0 else 1.5, true)
		draw_string(font, c + Vector2(-4, 5), "V", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("6b5a32"))
	for c in 4:   # company settlements
		var at := _p(CORNERS[c])
		draw_rect(Rect2(at - Vector2(17, 13), Vector2(34, 26)), OWNER_INK[c])
		draw_rect(Rect2(at - Vector2(17, 13), Vector2(34, 26)), Paper.INK, false, 1.5)
		draw_string(font, at + Vector2(-5, 6), str(c + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("f4ecd2"))
	# Clouds over everything you haven't explored.
	var clear := _clear_spots()
	var cols := 16
	var rows := 9
	for y in rows:
		for x in cols:
			var cell := Vector2((x + 0.5) / cols, (y + 0.5) / rows)
			var open := false
			for spot in clear:
				if Vector2((cell.x - spot.x) * 1.7, cell.y - spot.y).length() < 0.15: open = true
			if open: continue
			var c := _p(cell)
			var h := absi(hash(Vector2i(x, y)))
			for k in 3:
				var off := Vector2(float((h >> (k * 4)) % 13) - 6.0, float((h >> (k * 4 + 2)) % 9) - 4.0)
				draw_circle(c + off + Vector2((k - 1) * 14, 0), 20.0 + float(h % 5), Color(0.97, 0.97, 0.95, 0.93))
	# Labels on top: what you know, plus the landmarks everybody knows about.
	for k in VILLAGES.size():
		if not known(k): continue
		var c := _p(VILLAGES[k][0])
		var o := owner(k)
		draw_string(font, c + Vector2(14, 4), String(VILLAGES[k][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, OWNER_INK[o] if o >= 0 else Paper.INK)
		if k == _hover: draw_arc(c, 15.0, 0, TAU, 24, Color("e0a420"), 2.5, true)
	for k in 3:
		if _post_known(k): draw_string(font, _p(OUTPOSTS[k]) + Vector2(-20, 14), "OUTPOST", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("7a5a33"))
	for c in 4:
		var at := _p(CORNERS[c])
		var name := "%d  %s%s" % [c + 1, game.firm(c), "  (YOU)" if c == 0 else ""]
		var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var x := at.x - 17 if c % 2 == 0 else at.x + 17 - w
		var y := at.y + 28 if c < 2 else at.y - 19
		draw_string(font, Vector2(x, y), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, OWNER_INK[c])
	var pal := _p(PALACE)   # the palace pokes above the clouds
	draw_rect(Rect2(pal + Vector2(-20, -10), Vector2(40, 20)), Color("c9b48a"))
	draw_rect(Rect2(pal + Vector2(-7, -24), Vector2(14, 14)), Color("c9b48a"))
	draw_rect(Rect2(pal + Vector2(-20, -10), Vector2(40, 20)), Paper.INK, false, 1.5)
	draw_line(pal + Vector2(0, -24), pal + Vector2(0, -38), Paper.INK, 1.5)
	draw_colored_polygon(PackedVector2Array([pal + Vector2(0, -38), pal + Vector2(12, -34), pal + Vector2(0, -30)]), Paper.LABEL_RED)
	var pw := font.get_string_size("PALACE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string(font, pal + Vector2(-pw / 2, 26), "PALACE", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Paper.INK)
	draw_rect(Rect2(Vector2.ZERO, size), Paper.NAVY, false, 2.0)

	# Geographic inset. The republic above is schematic.
	var ex=game.co.main.expedition
	var box=Rect2(Vector2(size.x-167,8),Vector2(158,197))
	draw_rect(box,Color("173e38"))
	draw_string(font,box.position+Vector2(6,15),"Jungle   •   click",0,-1,13,Color.WHITE)
	var plot=func(p):return box.position+Vector2(10,133)+p*.21
	draw_circle(plot.call(Vector2(0,12)),4,Color("61ff87"))
	for i in ex.camps.size():
		var b=ex.camps[i]
		if b.clear: continue
		var point=plot.call(ex.at(b))
		if b.seen:
			draw_circle(point,4,Color("e86448"))
			draw_string(font,point+Vector2(4,0),str(i+1),0,-1,11,Color.WHITE)
	for ring in ex.rings():
		draw_circle(plot.call(ring.at),ring.r*.21,Color(1,.84,.1,.4))
		draw_arc(plot.call(ring.at),ring.r*.21,0,TAU,40,Color("ffd21f"),2.5)
	draw_circle(plot.call(game.co.here),3,Color.WHITE)
	draw_string(font,box.end-Vector2(151,6),"● You     Green • Home",0,-1,12,Color.WHITE)
