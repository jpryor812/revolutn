extends CanvasLayer
const Paper=preload("res://scripts/ui/paper.gd")
const GREEN=Color("093d37")
const GOLD=Color("ffd260")
const PAPER=Color("fff7df")
var g
var picks=[]
var company=LineEdit.new()
var captain=LineEdit.new()
var start_button=Button.new()
var tip

const INFO=["Improves every harvest.","Strengthens the home defense.","Advances research at your lab.","Discovers new partners and specialists.","Improves export earnings.","Reduces recruiting costs.","Brings in wood.","Brings in stone and metal."]

func add_text(parent,words,points,tint,font=null):
	var label=Paper.label(words,points,tint,font if font else Paper.typed())
	parent.add_child(label)
	return label

func style(b):
	b.custom_minimum_size.y=43
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size",17)
	b.add_theme_stylebox_override("normal",Paper.sheet(Color("225649"),Color("498071"),1,11,4))
	b.add_theme_stylebox_override("hover",Paper.sheet(Color("337964"),GOLD,1,11,4))
	b.add_theme_stylebox_override("focus",Paper.sheet(Color.TRANSPARENT,GOLD,2,0,4))
	b.add_theme_color_override("font_color",PAPER)

func setup(game):
	g=game
	layer=60
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	var bg=PanelContainer.new()
	add_child(bg)
	bg.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	bg.offset_left=54
	bg.offset_right=558
	bg.offset_top=-361
	bg.offset_bottom=361
	bg.custom_minimum_size=Vector2(504,722)
	bg.add_theme_stylebox_override("panel",Paper.sheet(Color("082e2bf6"),Color("d4ac60"),2,32,5))
	var col=VBoxContainer.new()
	bg.add_child(col)
	col.add_theme_constant_override("separation",9)
	add_text(col,"PLATANERA    /    THE FIVE PORTS     •     1910",15,GOLD,Paper.plate())
	add_text(col,"Banana Company",43,PAPER,Paper.stencil())
	add_text(col,"Five founders. One island. A race to $1 million.",17,Color("bbddcd"))
	col.add_child(HSeparator.new())
	var boxes=HBoxContainer.new()
	col.add_child(boxes)
	for edit in [captain,company]:
		boxes.add_child(edit)
		edit.placeholder_text="Founder name" if edit==captain else "Company name"
		edit.max_length=22
		style(edit)
		edit.add_theme_color_override("font_placeholder_color",Color("c3dbd2"))
		add_text_passthrough(edit)
	add_text(col,"FOUNDER    /    TWO LEVEL 2 SKILLS",15,GOLD,Paper.plate())
	var main=HBoxContainer.new()
	col.add_child(main)
	pick(main,0)
	pick(main,4)
	add_text(col,"All other skills start at level 1 and work passively.",15,PAPER)
	col.add_child(HSeparator.new())
	add_text(col,"ARRIVING CREW    /    CHOOSE THEIR SPECIALTIES",15,GOLD,Paper.plate())
	for i in 2:
		var row=HBoxContainer.new()
		col.add_child(row)
		var person=add_text(row,g.preview_names[i],19,PAPER)
		person.custom_minimum_size.x=218
		person.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		pick(row,i)
	tip=add_text(col,"",15,Color("bcdfd2"))
	tip.custom_minimum_size=Vector2(420,50)
	tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	col.add_child(HSeparator.new())
	add_text(col,"$2,500    •    16 × 16 lot    •    Dock & schooner",19,PAPER,Paper.typed_bold())
	add_text(col,"Plan at your pace   /   B build   /   Y start night",15,Color("bcdfd2"))
	var spacer=Control.new()
	spacer.size_flags_vertical=Control.SIZE_EXPAND_FILL
	col.add_child(spacer)
	var row=HBoxContainer.new()
	col.add_child(row)
	style(start_button)
	start_button.text="Step ashore    →"
	start_button.custom_minimum_size.y=54
	start_button.add_theme_stylebox_override("normal",Paper.sheet(GOLD,GOLD,0,14,4))
	start_button.add_theme_color_override("font_color",GREEN)
	start_button.pressed.connect(launch)
	row.add_child(start_button)
	if g.has_save():
		var resume=Button.new()
		style(resume)
		resume.text="Resume island"
		resume.pressed.connect(func():
			if not g.restore(): tip.text="Cannot read this save. Start a new island.")
		row.add_child(resume)
	update_picks()

func add_text_passthrough(edit):
	edit.text_submitted.connect(func(_s):edit.release_focus())

func pick(row,selected):
	var b=OptionButton.new()
	style(b)
	for i in g.jobs.size():
		b.add_item(g.jobs[i].capitalize()+"   Lv 2")
		b.get_popup().set_item_tooltip(i,INFO[i])
	b.select(selected)
	b.item_selected.connect(func(i):update_picks(i))
	row.add_child(b)
	picks.append(b)

func update_picks(i=-1):
	start_button.disabled=picks[0].selected==picks[1].selected
	if start_button.disabled: tip.text="Choose two different founder skills."
	elif picks[2].selected!=0 and picks[3].selected!=0: tip.text="One farmer can harvest and run the cart. You can switch jobs in Staff."
	elif i>=0: tip.text=INFO[i]
	else: tip.text="Farmers boost harvests and take crates to the dock automatically."

func launch():
	if not start_button.disabled and not g.started:
		g.start(picks.map(func(b):return g.jobs[b.selected]),company.text,captain.text)

func _unhandled_key_input(event):
	if not g.started and event.is_pressed() and not event.echo and event.keycode==KEY_ENTER:
		get_viewport().set_input_as_handled()
		launch()
