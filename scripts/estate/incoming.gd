extends Control
## Only warn inside the blast radius. A scoped player cannot always see the ring.
const Paper=preload("res://scripts/ui/paper.gd")
var game
var seconds:=0.
var title:=""

func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	size=Vector2(286,42)
	set_anchors_and_offsets_preset(PRESET_CENTER_TOP,PRESET_MODE_KEEP_SIZE)
	position.y=88
	hide()

func _process(_dt):
	if not is_instance_valid(game) or not game.m.exploring or not game.m.town_world.raid.active or game.m.survivor.dead or game.m.management.active:
		hide()
		return
	var best=INF
	var near=""
	var pos=game.m.survivor.global_position
	for round in game.siege.rounds:
		if pos.distance_to(round.landing)<=game.siege._radius() and round.state.remaining<best:
			best=round.state.remaining
			near="SHELL"
	for row in game.m.town_world.raid.soldiers:
		if row.has("fuse") and row.fuse<best and pos.distance_to(row.bomb_at)<=5.:
			best=row.fuse
			near="BOMB"
	if not near:
		hide()
		return
	title=near+"  •  "+("E TO LEAVE GUN" if game.m.campaign.turrets.gun else "MOVE CLEAR")
	seconds=best
	show()
	queue_redraw()

func _draw():
	var bright=Color("ffdc78")
	draw_rect(Rect2(Vector2.ZERO,size),Color("772618ee"))
	draw_rect(Rect2(Vector2.ZERO,size),bright,false,1.5)
	draw_string(ThemeDB.fallback_font,Vector2(12,25),title,HORIZONTAL_ALIGNMENT_LEFT,205,16,Color("fff7dc"))
	draw_string(Paper.typed_bold(),Vector2(209,25),"%.1fs"%seconds,HORIZONTAL_ALIGNMENT_RIGHT,64,17,bright)
	draw_rect(Rect2(2,34,(size.x-4)*clampf(seconds*.25,0.,1.),6),bright)
