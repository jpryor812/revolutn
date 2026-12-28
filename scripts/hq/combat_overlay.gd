extends Control
var fight
var hit=0.
var hurt=0.

func _draw():
	var c=size*.5
	var gold=Color("ffde78")
	var tone=gold if hit>0 else Color.WHITE
	var radius=24. if fight.mount else 11.
	draw_arc(c,radius,0.,TAU,48,Color(0,0,0,.6),3.,true)
	draw_arc(c,radius,0.,TAU,48,tone,1.25,true)
	for i in 4:
		var dir=Vector2.RIGHT.rotated(i*PI/2)
		draw_line(c+dir*4,c+dir*(radius+6),Color.BLACK,3.)
		draw_line(c+dir*4,c+dir*(radius+6),tone,1.)
	draw_circle(c,1.8,tone)
	if hurt>0:draw_rect(Rect2(Vector2.ZERO,size),Color(1,.2,.12,hurt),false,18.)
	var g=fight.g
	var unit=fight.closest(fight.player.position,fight.foes)
	if unit and not g.camera.is_position_in_frustum(unit.position):
		var v=g.camera.to_local(unit.position)
		var dir=Vector2(v.x, v.z if v.z>0 else -v.y).normalized()
		var pt=c+dir*minf(c.y*.58,c.x*.46)
		var n=dir.orthogonal()
		draw_colored_polygon(PackedVector2Array([pt+dir*13,pt+n*8,pt-n*8]),Color("ff8563"))
		draw_string(ThemeDB.fallback_font,pt+Vector2(-55,28),"%d m"%int(unit.position.distance_to(fight.player.position)),HORIZONTAL_ALIGNMENT_CENTER,110,16,Color.WHITE)
	var info=fight.context_hint()
	if not info:return
	var width=minf(size.x-20,ThemeDB.fallback_font.get_string_size(info,0,-1,17).x+38.)
	draw_rect(Rect2(c.x-width*.5,size.y-137,width,36),Color(.025,.12,.1,.9))
	draw_string(ThemeDB.fallback_font,Vector2(0,size.y-113),info,HORIZONTAL_ALIGNMENT_CENTER,size.x,17,gold)
