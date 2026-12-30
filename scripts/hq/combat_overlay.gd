extends Control
var fight
var hit=0.
var hurt=0.
var edges=ShaderMaterial.new()
var vignette=ColorRect.new()
var arrows=preload("res://scripts/ui/damage_indicator.gd").new()

var reticle
var sight=preload("res://scripts/town/gatling_sight.gd").new()
var marker_color=Color.WHITE
func _ready():
	edges.shader=preload("res://assets/fx/rider_damage.gdshader")
	vignette.material=edges
	vignette.mouse_filter=Control.MOUSE_FILTER_IGNORE
	vignette.color=Color.TRANSPARENT
	add_child(vignette)
	add_child(arrows)
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sight)
	sight.show_behind_parent=true
	sight.hide()
	var hud=load("res://scripts/ui/game_hud.gd")
	reticle=hud.Reticle.new()
	reticle.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(reticle)

func hitmarker(kind):
	hit=.3 if kind=="kill" else .18
	marker_color={"hit":Color("ff6a4d"),"head":Color("ffd34d"),"kill":Color("ff2a1a")}[kind]

func _draw():
	var c=size*.5
	var gold=Color("ffde78")
	reticle.position=c
	reticle.visible=not fight.mount
	var gun=fight.shooter
	reticle.dot=gun.aiming
	reticle.target_gap=clampf(tan(deg_to_rad(gun.current_spread()))*c.y/tan(deg_to_rad(gun.field*.5)),6.,90.)
	if hit>0.:
		for i in 4:
			var dir=Vector2.RIGHT.rotated(i*PI/2+.7854)
			draw_line(c+dir*4,c+dir*12,marker_color,2.,true)
	vignette.color.a=hurt*.78
	var g=fight.g
	var unit=fight.closest(fight.player.position,fight.alive)
	if unit and not g.camera.is_position_in_frustum(unit.position):
		var v=g.camera.to_local(unit.position)
		var dir=Vector2(v.x, v.z if v.z>0 else -v.y).normalized()
		var pt=c+dir*minf(c.y*.58,c.x*.46)
		var n=dir.orthogonal()
		draw_colored_polygon(PackedVector2Array([pt+dir*13,pt+n*8,pt-n*8]),Color("ff8563"))
		draw_string(ThemeDB.fallback_font,pt+Vector2(-55,28),"%d m"%int(unit.position.distance_to(fight.player.position)),HORIZONTAL_ALIGNMENT_CENTER,110,16,Color.WHITE)
	var at=fight.resupply_point()
	if at.is_finite() and at.distance_to(fight.player.position)>4.:
		var target=at+Vector3.UP*5.
		var pt=g.camera.unproject_position(target)
		if not g.camera.is_position_in_frustum(target):
			var v=g.camera.to_local(target)
			var direction=Vector2(v.x,v.z).normalized()
			pt=c+direction*minf(c.y*.64,c.x*.56)
		pt=pt.clamp(Vector2(100,126),size-Vector2(100,185))
		draw_colored_polygon(PackedVector2Array([pt+Vector2(0,11),pt+Vector2(10,0),pt+Vector2(0,-11),pt+Vector2(-10,0)]),gold)
		draw_rect(Rect2(pt+Vector2(-84,16),Vector2(168,29)),Color(.025,.12,.1,.88))
		draw_string(ThemeDB.fallback_font,pt+Vector2(-84,36),"Warehouse   •   %d m"%roundi(at.distance_to(fight.player.position)),HORIZONTAL_ALIGNMENT_CENTER,168,15,gold)
	var info=fight.context_hint()
	if not info:return
	var width=minf(size.x-20,ThemeDB.fallback_font.get_string_size(info,0,-1,17).x+38.)
	draw_rect(Rect2(c.x-width*.5,size.y-137,width,36),Color(.025,.12,.1,.9))
	draw_string(ThemeDB.fallback_font,Vector2(0,size.y-113),info,HORIZONTAL_ALIGNMENT_CENTER,size.x,17,gold)
