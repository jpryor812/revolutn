extends RefCounted
## Company broadsides share the journal's paper, press and fleet engravings.
const Paper=preload("res://scripts/ui/paper.gd")
const Stock=preload("res://scripts/ui/stock_plate.gd")
const FOREST=Color("124d43")
const LIGHT=Color("fff8dc")
const GOLD=Color("ffcf68")
const RED=Color("a53a24")
const MUTED=Color("71583b")

static func box(parent,vertical=true,gap=6):
	var b=VBoxContainer.new() if vertical else HBoxContainer.new()
	b.add_theme_constant_override("separation",gap)
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if parent:parent.add_child(b)
	return b

static func text(parent,words,points=16,color=FOREST,font=null):
	var l=Paper.label(str(words),points,color,font if font else Paper.typed())
	parent.add_child(l)
	return l

static func pad(parent,color,margin=12):
	var p=PanelContainer.new()
	p.add_theme_stylebox_override("panel",Paper.sheet(color,Color.TRANSPARENT,0,margin))
	p.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	return p
