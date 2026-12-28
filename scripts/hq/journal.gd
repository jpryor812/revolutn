extends CanvasLayer
const Paper=preload("res://scripts/ui/paper.gd")
const GREEN=Color("144639")
const CREAM=Color("fbf1d6")
const GOLD=Color("f9ce59")
const GROUPS={
	"Company":["Ledger","History"],
	"Operations":["Production","Works","Research"],
	"Commerce":["Shipping","Market","Fleet"],
	"Settlement":["Hiring","Build","Defense"],
	"Republic":["Villages","Recruiting","Republic"]
}
var g
var sidebar=PanelContainer.new()
var stack=VBoxContainer.new()
var body=VBoxContainer.new()
var scroll=ScrollContainer.new()
var nav=HBoxContainer.new()
var tabs=HBoxContainer.new()
var header=HBoxContainer.new()
var footer=HBoxContainer.new()
var clock=Label.new()
var stats=Label.new()
var conditions=Label.new()
var banner=Label.new()
var alert=Label.new()
var pop=ColorRect.new()
var dialog=VBoxContainer.new()
var current=""
var revision=0
var since=0.
var hover_at=0.
var flash_time=0.
var working=false
var stamina:ProgressBar
var endurance:Label

func edge(node,anchors,offsets):
	for i in 4:
		node.set_anchor(i,anchors[i])
		node.set_offset(i,offsets[i])

func panel(bg,rect,offsets,child,p=PanelContainer.new()):
	add_child(p)
	p.add_theme_stylebox_override("panel",Paper.sheet(bg,GREEN,1,8))
	edge(p,rect,offsets)
	p.add_child(child)
	return p

func setup(game):
	g=game
	layer=8
	panel(GOLD,[0,0,1,0],[0,0,0,60],header)
	var time_box=VBoxContainer.new()
	header.add_child(time_box)
	time_box.add_child(clock)
	time_box.add_child(stats)
	for l in [clock,stats]:
		l.add_theme_color_override("font_color",GREEN)
		l.add_theme_font_size_override("font_size",15)
	clock.add_theme_font_override("font",Paper.stencil())
	time_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(conditions)
	conditions.add_theme_font_size_override("font_size",14)
	conditions.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for speed in [0,1,2,4,8]:
		make_button(header,"Ⅱ" if not speed else str(speed)+"×",change_speed.bind(speed),false,"Pause   •   Space" if not speed else "Campaign speed",false)
	make_button(header,"Save",g.save_game,false,"F5",false)
	make_button(header,"Load",g.load_game,false,"F9",false)
	sidebar=panel(Paper.LEDGER,[0,0,.595,1],[0,60,0,-50],stack,sidebar)
	stack.add_child(nav)
	stack.add_child(tabs)
	stack.add_child(scroll)
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	var pad=MarginContainer.new()
	pad.add_theme_constant_override("margin_right",12)
	pad.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(pad)
	body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",5)
	pad.add_child(body)
	sidebar.hide()
	panel(GREEN,[0,1,1,1],[0,-50,0,0],footer)
	for link in [["Journal  L","Ledger"],["Build  B","Build"],["Crew","Hiring"],["Shipping","Shipping"],["Villages  M","Villages"],["Defense","Defense"]]:
		make_button(footer,link[0],g.toggle_page.bind(link[1]),false,"",false)
	make_button(footer,"View  Tab",g.switch_view,false,"Switch between headquarters and third person",false)
	footer.add_child(banner)
	banner.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	banner.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	banner.add_theme_font_size_override("font_size",13)
	banner.add_theme_color_override("font_color",CREAM)
	add_child(alert)
	edge(alert,[1,0,1,0],[-485,74,-14,120])
	alert.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	alert.add_theme_color_override("font_color",CREAM)
	alert.add_theme_stylebox_override("normal",Paper.sheet(GREEN,GOLD,2,12))
	alert.hide()
	stamina=ProgressBar.new()
	endurance=Label.new()
	add_child(stamina)
	edge(stamina,[0,1,0,1],[18,-80,232,-64])
	add_child(endurance)
	edge(endurance,[0,1,0,1],[18,-107,232,-82])
	endurance.add_theme_font_size_override("font_size",15)
	endurance.add_theme_color_override("font_color",CREAM)
	endurance.add_theme_color_override("font_outline_color",GREEN)
	endurance.add_theme_constant_override("outline_size",6)
	endurance.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stamina.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stamina.show_percentage=false
	stamina.add_theme_stylebox_override("background",Paper.sheet(GREEN,CREAM,1,0,4))
	stamina.add_theme_stylebox_override("fill",Paper.sheet(GOLD,GREEN,1,0,4))
	add_child(pop)
	pop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pop.color=Color(0.03,.08,.06,.6)
	var center=CenterContainer.new()
	pop.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var window=PanelContainer.new()
	center.add_child(window)
	window.custom_minimum_size.x=630
	window.add_theme_stylebox_override("panel",Paper.sheet(CREAM,GREEN,4,23))
	window.add_child(dialog)
	dialog.add_theme_constant_override("separation",14)
	pop.hide()

func change_speed(v):
	g.paused=v==0
	if v: g.speed=float(v)
	g.cursor()

func empty(node):
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func make_button(parent,title,cb,disabled=false,tip="",expand=true,active=false):
	var b=Button.new()
	b.text=str(title)
	b.tooltip_text=str(tip)
	b.disabled=bool(disabled)
	b.focus_mode=Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size",14)
	b.add_theme_stylebox_override("normal",Paper.sheet(GREEN if active else Color("ead8ab"),Color("ac935e"),1,8,3))
	b.add_theme_stylebox_override("hover",Paper.sheet(GOLD,GREEN,1,8,3))
	b.add_theme_stylebox_override("pressed",Paper.sheet(Paper.KRAFT_DARK,GREEN,1,8,3))
	b.add_theme_stylebox_override("disabled",Paper.sheet(Color("e4decb"),Color("cbc1a8"),1,8,3))
	for style in ["font_color","font_hover_color","font_pressed_color","font_disabled_color"]:
		b.add_theme_color_override(style,CREAM if active and style=="font_color" else (Color("766e5e") if style=="font_disabled_color" else GREEN))
	if expand:b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	b.pressed.connect(invoke.bind(cb))
	return b

func invoke(cb):
	if cb.is_valid():cb.call()
	if sidebar.visible: refresh.call_deferred()

func modal(title,words,actions):
	empty(dialog)
	dialog.add_child(Paper.label(str(title),26,GREEN,Paper.stencil(),true))
	dialog.add_child(Paper.label(str(words),17,Paper.INK,ThemeDB.fallback_font,true))
	for a in actions:
		make_button(dialog,a[0],choose.bind(a[1]),a[2] if a.size()>2 else false)
	pop.show()

func choose(cb):
	pop.hide()
	if cb.is_valid():cb.call()
	g.next_event()

func flash(words):
	alert.text=str(words)
	flash_time=4.8
	alert.show()

func heading(title):
	var l=Paper.label(str(title),17,CREAM,Paper.stencil(),true)
	l.add_theme_stylebox_override("normal",Paper.sheet(GREEN,Color.TRANSPARENT,0,7))
	body.add_child(l)

func text(words):
	body.add_child(Paper.label(str(words),15,Paper.INK,ThemeDB.fallback_font,true))

func row(title,value="",hint=""):
	var h=HBoxContainer.new()
	body.add_child(h)
	var a=Paper.label(str(title),15,Paper.INK,ThemeDB.fallback_font,true)
	h.add_child(a)
	var b=Paper.label(str(value),15,GREEN,ThemeDB.fallback_font,true)
	b.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(b)
	if hint!="":
		h.tooltip_text=str(hint)
		h.mouse_filter=Control.MOUSE_FILTER_PASS

func action(title,cb,disabled=false,tip=""):
	return make_button(body,title,cb,disabled,tip)

func buttons(options):
	var line=HFlowContainer.new()
	body.add_child(line)
	for a in options:
		make_button(line,a[0],a[1],a[2] if a.size()>2 else false,a[3] if a.size()>3 else "",false,a[4] if a.size()>4 else false)

func table(headers,rows):
	var grid=GridContainer.new()
	body.add_child(grid)
	grid.columns=headers.size()
	grid.add_theme_constant_override("h_separation",1)
	grid.add_theme_constant_override("v_separation",1)
	var i=0
	for data in [headers]+rows:
		for j in headers.size():
			var l=Paper.label(str(data[j]) if j<data.size() else "",14,GREEN if i==0 else Paper.INK,ThemeDB.fallback_font,true)
			l.add_theme_stylebox_override("normal",Paper.sheet(Color("edd59c") if not i else (Color("fff8e5") if i%2 else Color("eee4ca")),Color.TRANSPARENT,0,5))
			l.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT if not j else HORIZONTAL_ALIGNMENT_RIGHT
			if not j and headers.size()>=3:l.custom_minimum_size.x=155
			grid.add_child(l)
		i+=1

func refresh():
	if working:return
	working=true
	sidebar.visible=g.page!=""
	if not sidebar.visible:
		current=""
		working=false
		return
	var old=scroll.scroll_vertical
	if current!=g.page:
		old=0
		current=g.page
		empty(nav)
		empty(tabs)
		for group in ([] if g.landing.opening else GROUPS):
			var pages=GROUPS[group]
			make_button(nav,group,g.show_page.bind(pages[0]),false,"",true,current in pages)
			if current in pages:
				for key in pages:make_button(tabs,key,g.show_page.bind(key),false,"",true,current==key)
		if not g.landing.opening:make_button(nav,"Close",g.close_page,false,"Esc",false)
	empty(body)
	g.draw_panel(self,current)
	scroll.set_deferred("scroll_vertical",old)
	working=false
	since=0.

func frame(dt):
	var motion=g.combat.motion
	stamina.visible=g.third and not pop.visible and not g.page and (motion.sprinting or motion.stamina<100.)
	endurance.visible=stamina.visible
	if stamina.visible:
		endurance.text="Catching breath" if motion.exhausted else "Stamina"
		stamina.value=motion.stamina
		stamina.get_theme_stylebox("fill").bg_color=Color("ee7353") if motion.exhausted else GOLD
	since+=dt
	flash_time-=dt
	alert.visible=flash_time>0.
	for button in footer.get_children():
		if button is Button:button.visible=not g.landing.opening
	var s=g.s
	var n=g.population()
	var rate="0.1×" if g.battle else ("¼×" if g.third else "%d×"%g.speed)
	clock.text="BANANA COMPANY    •    Week %d   %s    %s"%[s.week,g.clock_text(),"Paused" if g.frozen() else ("Welcome" if g.landing.opening else rate)]
	stats.text="$%d    Wood %d    Stone %d    Metal %d    •    Lv %d    %d / %d XP"%[s.cash,s.wood,s.stone,s.metal,s.level,s.xp,g.goal()]
	conditions.text="People %d   Beds %d   Food %d   Water %d   Joy %d / %d\n%s"%[n,s.beds,s.food,s.water,s.happy,g.need(),g.condition_line()]
	conditions.add_theme_color_override("font_color",Paper.LABEL_RED if s.short_since>=0 else GREEN)
	banner.text=g.status()
	if sidebar.visible and not g.landing.opening and since>1.5 and not pop.visible and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		refresh()
