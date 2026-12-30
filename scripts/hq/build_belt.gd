extends VBoxContainer
## The on-foot build strip uses the original journal's thumbnail studio.
const Board=preload("res://scripts/ui/settlement_board.gd")
const Paper=preload("res://scripts/ui/paper.gd")
const C=preload("res://scripts/hq/catalog.gd")
var builder
var groups=C.GROUPS.keys()
var row=0
var index=0
var restricted=false
var choosing=false
var kinds=[]
var tools=HBoxContainer.new()
var tool_title=Label.new()
var tool_plan=""
var timing

func setup(owner_build):
	builder=owner_build
	hide()
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	builder.g.ui.edge(self,[0,1,1,1],[8,-212,-8,-50])
	alignment=BoxContainer.ALIGNMENT_END
	grow_vertical=Control.GROW_DIRECTION_BEGIN
	# The old overhead construction strip sits immediately above the footer.
	var ui=builder.g.ui
	ui.add_child(tools)
	ui.edge(tools,[.5,1,.5,1],[-424,-107,424,-60])
	tools.grow_horizontal=Control.GROW_DIRECTION_BOTH
	tools.hide()
	ui.make_button(tools,"Materials",builder.show_materials,false,"Buy supplies from Captain Hale",false)
	ui.make_button(tools,"↑",step_plan.bind(-1,0),false,"Previous group",false)
	ui.make_button(tools,"↓",step_plan.bind(1,0),false,"Next group",false)
	ui.make_button(tools,"‹",step_plan.bind(0,-1),false,"Previous plan",false)
	tool_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	tool_title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	tool_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tool_title.add_theme_font_size_override("font_size",14)
	tool_title.add_theme_stylebox_override("normal",Paper.sheet(Color("144d41"),Color("daa439"),1,4,3))
	tools.add_child(tool_title)
	ui.make_button(tools,"›",step_plan.bind(0,1),false,"Next plan",false)
	timing=ui.make_button(tools,"Instant 4×   F",builder.toggle_timing,false,"Toggle instant construction. Four times the cash, same materials.",false)
	ui.make_button(tools,"Rotate  R",builder.rotate_plan,false,"",false)
	ui.make_button(tools,"Done",builder.cancel)
	for child in tools.get_children():
		if child is Button:
			child.custom_minimum_size.x=42
			child.size_flags_horizontal=Control.SIZE_FILL

func sync_tools():
	tools.visible=not builder.g.third and not builder.guided()
	if not tools.visible or tool_plan==builder.selected:return
	tool_plan=builder.selected
	var def=C.ITEMS.get(tool_plan)
	timing.visible=builder.can_toggle()
	timing.text="Queue 1×   F" if builder.instant() else "Instant 4×   F"
	if not def:
		tool_title.text="Clear land   •   Drag across trees or rocks"
		return
	for group in groups:
		if tool_plan not in C.GROUPS[group]:continue
		tool_title.text="%s    •    %s\n%s"%["Instant 4×" if builder.instant() else group,def.title,builder.price(def,1)]
		return

func step_plan(group_step,slot_step):
	var at=0
	for i in groups.size():
		if builder.selected in C.GROUPS[groups[i]]:at=i
	var group=groups[posmod(at+group_step,groups.size())]
	var options=C.GROUPS[group].filter(func(k):return C.ITEMS[k].level<=builder.g.s.level)
	if group=="Village":options.append("clear")
	if not options:return
	var slot=0 if group_step else posmod(options.find(builder.selected)+slot_step,options.size())
	builder.select_category(group)
	builder.choose_overhead(options[slot])
	sync_tools()

func navigate(key):
	match key:
		KEY_UP:step_plan(-1,0)
		KEY_DOWN:step_plan(1,0)
		KEY_LEFT:step_plan(0,-1)
		KEY_RIGHT:step_plan(0,1)
		_:return false
	return true

func start(guide):
	restricted=guide
	choosing=guide
	builder.g.combat.shooter.cancel()
	if guide:
		kinds=["barricade"]
		index=0
		draw_cards()
	else:
		index=0
		select_item()

func select_item():
	kinds=C.GROUPS[groups[row]].duplicate()
	if row==0:kinds.append("clear")
	index=posmod(index,kinds.size())
	var previous_pitch=builder.g.pitch
	builder.choose(kinds[index])
	# A tall building needs more room ahead of the camera than a fence.
	builder.g.pitch=clampf(previous_pitch,-.16,-.105) if kinds[index]!="clear" and C.ITEMS[kinds[index]].size.length()>8. else minf(previous_pitch,-.20)
	builder.g.update_camera()
	builder.frame(0.)
	draw_cards()

func controls(e):
	if not visible:return false
	var code=0
	if e is InputEventKey and e.pressed:code=e.keycode
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP:code=KEY_UP
			MOUSE_BUTTON_WHEEL_DOWN:code=KEY_DOWN
			MOUSE_BUTTON_WHEEL_LEFT:code=KEY_LEFT
			MOUSE_BUTTON_WHEEL_RIGHT:code=KEY_RIGHT
			MOUSE_BUTTON_LEFT:code=KEY_ENTER
			MOUSE_BUTTON_RIGHT:code=KEY_ESCAPE
	if code in [KEY_B,KEY_ESCAPE]:
		builder.cancel()
		return true
	if choosing and code in [KEY_ENTER,KEY_KP_ENTER]:
		builder.g.landing.choose_post()
		return true
	if code in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN] or (code>=KEY_1 and code<=KEY_9):
		if restricted:return true
		if code in [KEY_UP,KEY_DOWN]:
			row=posmod(row+(1 if code==KEY_DOWN else -1),groups.size())
			index=0
		elif code in [KEY_LEFT,KEY_RIGHT]:index+=1 if code==KEY_RIGHT else -1
		else:index=mini(code-KEY_1,kinds.size()-1)
		select_item()
		return true
	return choosing

func label_for(parent,words,pt,ink,width):
	var l=Paper.label(words,pt,ink,ThemeDB.fallback_font)
	l.clip_text=true
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x=width
	parent.add_child(l)
	return l

func draw_cards():
	for child in get_children():
		remove_child(child)
		child.queue_free()
	show()
	var line="Defense    •    Select Barricade with Enter or left click" if choosing else "Defense    •    Aim at the gold flag and click when green"
	if not restricted:
		line="↑ ↓  %s   •   ← →  Item %d / %d   •   R  Rotate   •   Click  Place   •   B  Close"%[groups[row],index+1,kinds.size()]
		if builder.can_toggle():line=("Instant 4×   •   F  Queue 1×" if builder.instant() else "Queue 1×   •   F  Instant 4× cash")+"   /   "+line
		elif builder.instant():line="Instant build   •   4× cash      "+line
	var title=label_for(self,line,14,Color("fff2cd"),0)
	title.add_theme_stylebox_override("normal",Paper.sheet(Color("144d41"),Color("daa439"),1,4,3))
	var cards=HBoxContainer.new()
	cards.alignment=BoxContainer.ALIGNMENT_CENTER
	add_child(cards)
	var count=mini(kinds.size(),7 if get_viewport_rect().size.x>=1260 else (5 if get_viewport_rect().size.x>=870 else 3))
	for slot in count:
		var at=posmod(index+slot-floori(count*.5),kinds.size())
		var kind=kinds[at]
		var picked=at==index
		var panel=PanelContainer.new()
		cards.add_child(panel)
		panel.add_theme_stylebox_override("panel",Paper.sheet(Color("ffdd87") if picked else Color("fcf1d5"),Color("de9309") if picked else Color("255749"),3 if picked else 1,4,4))
		var card=VBoxContainer.new()
		card.add_theme_constant_override("separation",0)
		panel.add_child(card)
		var width=160 if picked else 146
		var d=C.ITEMS.get(kind,{})
		var locked=d and builder.g.s.level<d.level
		if d:
			var shot=TextureRect.new()
			shot.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			shot.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			shot.custom_minimum_size=Vector2(width,60)
			shot.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			shot.texture=Board.Thumbs.of({"id":"estate_"+kind},self,model.bind(kind))
			card.add_child(shot)
		else:label_for(card,"✕",31,Paper.INK,width).custom_minimum_size.y=60
		label_for(card,("▶ " if picked else "")+d.get("title","Clear land"),13,Paper.INK,width)
		label_for(card,d.get("benefit","Wood or stone"),12,Color("12574b"),width)
		var cost=builder.price(d,1) if d else "Select terrain"
		if cost.length()>23:
			cost=cost.replace("   ","  ").replace(" wood","w").replace(" stone","s").replace(" metal","m")
		label_for(card,"Level %d"%d.level if locked else cost,11,Color("942e21") if locked else Paper.INK,width)

func model(kind):
	var b={"id":0,"kind":kind,"x":0.,"z":0.,"progress":1.,"hp":100,"turn":0}
	var node=builder.g.land.materials.make(b,builder.g.land)
	node.position=Vector3.ZERO
	return node
