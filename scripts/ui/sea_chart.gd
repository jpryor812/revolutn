extends Control
## A pilot's chart of the Americas: the Republic of Platanera is the island in the Caribbean,
## dashed sea lanes run to every port, ports your salespeople can't reach yet are greyed out, and
## little steamers move along the lanes while a cargo is at sea. Liverpool is off the right edge.
const Paper = preload("res://scripts/ui/paper.gd")
var trade: RefCounted

const SEA := Color("a9d2ca")
const LAND := Color("f1dfaf")
const COAST := Color("8a7a55")
const HOME := Vector2(0.585, 0.835)
## Port positions, then the lane's turning points from home (all as fractions of the chart).
const PORTS := {
	"havana": [Vector2(0.475, 0.625), [Vector2(0.52, 0.74)]],
	"miami": [Vector2(0.515, 0.52), [Vector2(0.64, 0.72), Vector2(0.58, 0.57)]],
	"new_orleans": [Vector2(0.365, 0.395), [Vector2(0.42, 0.74), Vector2(0.40, 0.52)]],
	"houston": [Vector2(0.285, 0.425), [Vector2(0.42, 0.74), Vector2(0.34, 0.52)]],
	"new_york": [Vector2(0.655, 0.225), [Vector2(0.68, 0.68), Vector2(0.68, 0.40)]],
	"boston": [Vector2(0.70, 0.165), [Vector2(0.70, 0.68), Vector2(0.74, 0.32)]],
	"liverpool": [Vector2(0.975, 0.16), [Vector2(0.74, 0.70), Vector2(0.92, 0.36)]]}
## North America down to Panama, as one coastline (clockwise from the north-west).
const MAINLAND := [Vector2(0.0, 0.0), Vector2(0.80, 0.0), Vector2(0.78, 0.06), Vector2(0.72, 0.12),
	Vector2(0.69, 0.18), Vector2(0.64, 0.23), Vector2(0.60, 0.30), Vector2(0.56, 0.36), Vector2(0.535, 0.44),
	Vector2(0.53, 0.50), Vector2(0.515, 0.565), Vector2(0.50, 0.56), Vector2(0.48, 0.49), Vector2(0.46, 0.43),
	Vector2(0.42, 0.41), Vector2(0.38, 0.40), Vector2(0.35, 0.41), Vector2(0.31, 0.42), Vector2(0.28, 0.44),
	Vector2(0.265, 0.50), Vector2(0.27, 0.57), Vector2(0.30, 0.61), Vector2(0.33, 0.60), Vector2(0.355, 0.62),
	Vector2(0.345, 0.68), Vector2(0.36, 0.76), Vector2(0.38, 0.84), Vector2(0.41, 0.90), Vector2(0.44, 0.93),
	Vector2(0.43, 0.97), Vector2(0.39, 0.95), Vector2(0.35, 0.90), Vector2(0.30, 0.84), Vector2(0.24, 0.78),
	Vector2(0.18, 0.70), Vector2(0.15, 0.62), Vector2(0.11, 0.53), Vector2(0.08, 0.45), Vector2(0.06, 0.38),
	Vector2(0.05, 0.28), Vector2(0.04, 0.16), Vector2(0.0, 0.10)]
const CUBA := [Vector2(0.44, 0.62), Vector2(0.48, 0.61), Vector2(0.53, 0.62), Vector2(0.58, 0.645),
	Vector2(0.61, 0.665), Vector2(0.57, 0.67), Vector2(0.52, 0.655), Vector2(0.47, 0.645)]
const SOUTH := [Vector2(0.45, 1.0), Vector2(0.47, 0.95), Vector2(0.53, 0.925), Vector2(0.62, 0.92),
	Vector2(0.72, 0.93), Vector2(0.80, 0.955), Vector2(0.86, 1.0)]
## Which side of its dot each port's name sits on, so close neighbours don't collide.
const LEFT := {"houston": true, "havana": true, "liverpool": true, "boston": true}
const DROP := {"new_york": 16.0, "boston": -11.0, "houston": 20.0, "miami": 0.0,"havana": 13.0,"new_orleans": -12.0}
const ISLES := [[Vector2(0.63, 0.70), 0.012], [Vector2(0.67, 0.685), 0.018], [Vector2(0.72, 0.70), 0.010]]

func _ready() -> void:
	texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	clip_contents=true
	mouse_filter = Control.MOUSE_FILTER_PASS
	var t := Timer.new()
	t.wait_time = 0.5
	t.autostart = true
	add_child(t)
	t.timeout.connect(queue_redraw)

func _p(v: Vector2) -> Vector2:
	return v * size

func _poly(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in points: out.append(_p(v))
	return out

func _lane(id: String) -> PackedVector2Array:
	var out := PackedVector2Array([_p(HOME)])
	var spec: Array = PORTS.get(id, [Vector2(0.5, 0.3), []])
	for v in spec[1]: out.append(_p(v))
	out.append(_p(spec[0]))
	return out

## A point `f` (0..1) of the way along a lane.
static func along(line: PackedVector2Array, f: float) -> Vector2:
	var total := 0.0
	for i in line.size() - 1: total += line[i].distance_to(line[i + 1])
	var want := total * clampf(f, 0.0, 1.0)
	for i in line.size() - 1:
		var d := line[i].distance_to(line[i + 1])
		if want <= d: return line[i].lerp(line[i + 1], want / maxf(d, 0.001))
		want -= d
	return line[line.size() - 1]

func _dashes(line: PackedVector2Array, col: Color, width: float) -> void:
	var total := 0.0
	for i in line.size() - 1: total += line[i].distance_to(line[i + 1])
	var n := maxi(4, int(total / 9.0))
	for k in n:
		if k % 2 == 0:
			draw_line(along(line, float(k) / n), along(line, float(k + 1) / n), col, width,true)

func _compass(c:Vector2,r:float):
	var ink=Color("29615c")
	draw_circle(c,r*.73,Color("f7ebc6"),true,-1,true)
	draw_circle(c,r*.78,ink,false,1.,true)
	draw_circle(c,r*.64,COAST,false,1.,true)
	for i in 8:
		var axis=Vector2.UP.rotated(i*PI/4)
		var tip=c+axis*r*(.6 if i%2 else 1.)
		var side=c+axis*r*.2
		var root_point=side+axis.orthogonal()*r*.14
		draw_colored_polygon([c,root_point,tip],Color("bc542f") if not i else ink)
		draw_colored_polygon([c,tip,2*side-root_point],Color("e5ab46"))
		draw_polyline([root_point,tip,2*side-root_point],ink,1.,true)
	draw_circle(c,r*.13,ink,true,-1,true)
	draw_string(Paper.plate(),c+Vector2(-5,-r-3),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,11,ink)

func _coast(poly:PackedVector2Array):
	var ring=poly.duplicate()
	ring.append(poly[0])
	draw_polyline(ring,Color("91bfb8"),10.,true)
	draw_polyline(ring,Color("d7ead3"),6.,true)
	draw_colored_polygon(poly,LAND)
	draw_polyline(ring,COAST,1.2,true)

func _draw() -> void:
	if trade == null: return
	draw_rect(Rect2(Vector2.ZERO, size), SEA)
	for i in 9:   # faint graticule
		var x := size.x * (i + 0.5) / 9.0
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.2, 0.35, 0.35, 0.10), 1.0)
	for i in 5:
		var y := size.y * (i + 0.5) / 5.0
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.2, 0.35, 0.35, 0.10), 1.0)
	for shape in [MAINLAND, CUBA, SOUTH]:
		_coast(_poly(shape))
	for isle in ISLES:
		var poly=PackedVector2Array()
		for corner in [Vector2(-1.1,.23),Vector2(-.68,-.4),Vector2(-.25,-.27),Vector2(.25,-.67),Vector2(.92,-.2),Vector2(1.12,.14),Vector2(.2,.52),Vector2(-.36,.4)]:
			poly.append(_p(isle[0])+corner*isle[1]*size.x)
		_coast(poly)
	_compass(_p(Vector2(.097,.75)),minf(size.x*.05,size.y*.105))
	var font: Font = Paper.plate()
	var faint := Color(COAST, 0.75)
	draw_string(font, _p(Vector2(0.24, 0.22)), "UNITED STATES", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, faint)
	draw_string(font, _p(Vector2(0.16, 0.59)), "MEXICO", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, faint)
	draw_string(font, _p(Vector2(0.55, 0.985)), "SOUTH AMERICA", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, faint)
	draw_string(font, _p(Vector2(0.75, 0.55)), "ATLANTIC", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("6d8f8a"))
	draw_string(font, _p(Vector2(0.06, 0.94)), "PACIFIC", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("6d8f8a"))
	var busy := {}
	for c in trade.open_contracts(): busy[String(c.port)] = true
	var level: int = trade.sales_level()
	var labels=[]
	for p in trade.ports():
		var id := String(p.id)
		var locked: bool = int(p.get("level", 1)) > level or not trade.supports(id)
		var lit: bool = busy.has(id)
		var col := Paper.LABEL_GREEN if lit else (Color(Paper.NAVY, 0.28) if locked else Color(Paper.NAVY, 0.75))
		var lane := _lane(id)
		_dashes(lane, col, 2.6 if lit else 1.3)
		var at := lane[lane.size() - 1]
		# Keep inactive lanes faint but their port requirements legible.
		if locked:col=Color("5b5145")
		draw_circle(at, 5.8 if not locked else 4.4, col,true,-1,true)
		draw_circle(at, 3.2 if not locked else 2.2, Color("f3c623") if lit else Color("fff1ca"),true,-1,true)
		var name := ("→ " if id=="liverpool" else "")+String(p.city).to_upper()
		var right: bool = not LEFT.has(id)
		var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var dx := 8.0 if right else -w - 8.0
		labels.append([at+Vector2(dx,-3+float(DROP.get(id,0.))),name,12,col,id])
		var sub:String
		if trade.has_method("lane_label"):
			sub=trade.lane_label(p).to_upper()
		else:
			sub=trade.CLASSES[trade.tier(id)].to_upper()+" • "+(("SALES LV %d"%int(p.level) if int(p.get("level",1))>level else "NOT OWNED") if locked else Paper.span(trade.voyage_minutes(p)).to_upper())
		var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		labels.append([at+Vector2(dx if right else -sw-8.,10+float(DROP.get(id,0.))),sub,9,col,id])
	# A fine paper/sea halo keeps type legible over routes and shorelines.
	for label in labels:
		var halo=LAND if label[4] in ["boston","new_orleans","houston"] else SEA
		draw_string_outline(font,label[0],label[1],HORIZONTAL_ALIGNMENT_LEFT,-1,label[2],2,halo)
		draw_string(font,label[0],label[1],HORIZONTAL_ALIGNMENT_LEFT,-1,label[2],label[3])
	# Home: the Republic of Platanera.
	var home := _p(HOME)
	draw_circle(home, 11.0, Color("6f9a4b"),true,-1,true)
	draw_circle(home + Vector2(5, -3), 6.0, Color("7fae58"),true,-1,true)
	draw_circle(home, 4.0, Color("f3c623"),true,-1,true)
	draw_arc(home, 13.0, 0, TAU, 36, Paper.INK, 1.5,true)
	draw_string(font, home + Vector2(17, 12), "PLATANERA", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Paper.INK)
	var drawn:={}
	for v in trade.voyages:
		var hull:int=v.get("hull",-1)
		if hull>=0 and drawn.has(hull): continue
		drawn[hull]=true
		var c: Dictionary = trade.contract(int(v.contract))
		var lane := _lane(String(c.get("port", "")))
		var f: float = clampf((trade.now() - float(v.sail)) / maxf(1.0, float(v.arrive) - float(v.sail)), 0.0, 1.0)
		var s := along(lane, f)
		preload("res://scripts/ui/boat_icon.gd").paint(self,v.get("boat","coaster"),s,.3)
	draw_rect(Rect2(Vector2.ZERO, size), Paper.NAVY, false, 2.0)
	draw_string(font, Vector2(size.x - 150, size.y - 32), "Hale's soundings, 1909", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(Paper.INK, 0.6))
