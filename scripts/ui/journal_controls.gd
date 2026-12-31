extends RefCounted
## Journal navigation uses connected tab strips. Actions have a solid face.
## Keep the same geometry across selection, hover, focus and disabled states.
const Paper=preload("res://scripts/ui/paper.gd")
const INK=Color("103f39")
const TEAL=Color("155b50")
const MIST=Color("deece6")
const ACTIVE=Color("10483f")
const LIGHT=Color("f8fffa")
const GOLD=Color("f5c353")
const ALERT=Color("982e27")

static func _face(fill:Color,rule:Color,pad:int)->StyleBoxFlat:
	var face=Paper.sheet(fill,rule,0,pad)
	face.border_width_bottom=2
	face.content_margin_top=4
	face.content_margin_bottom=4
	return face

static func select(b:Button,selected:bool,due:=false):
	var tab=b.get_meta("journal_tab",false)
	var appearance=int(tab)+2*int(selected)+4*int(due)
	if b.get_meta("journal_appearance",-1)==appearance: return
	b.set_meta("journal_appearance",appearance)
	var fill:Color=(ALERT if due else ACTIVE) if selected else (MIST if tab else TEAL)
	var line:Color=GOLD if selected else (Color("98bdb0") if tab else INK)
	var ink:Color=LIGHT if selected or not tab else INK
	if due and not selected: ink=ALERT
	b.add_theme_stylebox_override("normal",_face(fill,line,6 if tab else 9))
	b.add_theme_stylebox_override("hover",_face(fill.lightened(.09) if selected else Color("b5e2d3"),GOLD if selected else TEAL,6 if tab else 9))
	b.add_theme_color_override("font_hover_color",LIGHT if selected else INK)
	b.add_theme_color_override("font_color",ink)
	b.add_theme_color_override("font_focus_color",ink)

static func setup(b:Button,tab:=false,selected:=false):
	b.set_meta("journal_tab",tab)
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.custom_minimum_size.y=maxf(b.custom_minimum_size.y,34.)
	var pad=6 if tab else 9
	select(b,selected)
	b.add_theme_stylebox_override("pressed",_face(INK,GOLD,pad))
	b.add_theme_stylebox_override("disabled",_face(Color("dce2e1"),Color("bdc9c5"),pad))
	b.add_theme_stylebox_override("focus",Paper.sheet(Color.TRANSPARENT,Color("dd9226"),2,0))
	b.add_theme_color_override("font_pressed_color",LIGHT)
	b.add_theme_color_override("font_disabled_color",Color("53635e"))
