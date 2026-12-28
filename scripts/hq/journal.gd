extends CanvasLayer
const Paper=preload("res://scripts/ui/paper.gd")
const GREEN=Color("144639")
const CREAM=Color("fbf1d6")
const GOLD=Color("f9ce59")
const GROUPS={
	"Company":["Ledger","History"],
	"Operations":["Production","Logistics","Works","Research"],
	"Commerce":["Shipping","Manifest","Fleet","Market"],
	"Settlement":["Hiring","Settlement","Build","Defense"],
	"Republic":["Villages","Recruiting","Competition","Republic"]
}
var g
var sidebar
var body
var scroll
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
var stamina
var skills
var quickshot
var ammo
var roster_stamp=0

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
	for speed in [0,.5,1,2,4,8]:
		make_button(header,"Ⅱ" if not speed else str(speed)+"×",change_speed.bind(speed),false,"Pause   •   Space" if not speed else "Campaign speed",false)
	make_button(header,"Save",g.save_game,false,"F5",false)
	make_button(header,"Load",g.load_game,false,"F9",false)
	sidebar=load("res://scripts/hq/estate_journal.gd").new()
	add_child(sidebar)
	sidebar.connect_estate(self)
	body=sidebar.body
	scroll=sidebar.scroll
	panel(GREEN,[0,1,1,1],[0,-50,0,0],footer)
	for link in [["Ledger  L","Ledger"],["Build  B","Build"],["Hiring","Hiring"],["Shipping","Shipping"],["Villages  M","Villages"],["Defense","Defense"]]:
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
	stamina=preload("res://scripts/ui/vitals.gd").new()
	add_child(stamina)
	edge(stamina,[.5,1,.5,1],[-192,-111,192,-53])
	quickshot=preload("res://scripts/ui/focus_overlay.gd").new()
	add_child(quickshot)
	ammo=Label.new()
	add_child(ammo)
	edge(ammo,[1,1,1,1],[-362,-112,-18,-56])
	ammo.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	ammo.add_theme_color_override("font_color",CREAM)
	ammo.add_theme_color_override("font_outline_color",GREEN)
	ammo.add_theme_constant_override("outline_size",5)
	ammo.mouse_filter=Control.MOUSE_FILTER_IGNORE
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

func open_skills():
	if skills:return
	skills=preload("res://scripts/hq/estate_skills.gd").new()
	skills.attach(g)
	add_child(skills)
	g.cursor()

func close_skills():
	if not skills:return
	skills.hide()
	skills.queue_free()
	skills=null
	if g.page:refresh()
	g.cursor()

func change_speed(v):
	g.paused=v==0
	if v: g.speed=float(v)
	else:g.combat.shooter.cancel()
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

func roster_version():
	# Training fractions tick constantly. The visible grid changes only on
	# promotions, shift boundaries, assignments, changes in staff or services.
	var rows=[]
	for p in g.s.people:
		rows.append([p.id,p.status,p.role,p.level,g.town.locked(p)])
	return hash([rows,g.s.passengers.size(),g.town.shortages,g.town.desk.petition,g.land.revision,g.town.desk.arrears,g.town.desk.last_sales,g.economy.e.today.close])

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
		sidebar.select_page(current)
	empty(body)
	g.draw_panel(self,current)
	if current=="Hiring":roster_stamp=roster_version()
	scroll.set_deferred("scroll_vertical",old)
	working=false
	since=0.

func frame(dt):
	var motion=g.combat.motion
	var gun=g.combat.shooter
	stamina.visible=g.third and not pop.visible and not g.page
	quickshot.visible=stamina.visible
	quickshot.show_state(gun.focus)
	if stamina.visible:
		stamina.hp=g.combat.hp
		stamina.stamina=motion.stamina*.01
		stamina.winded=motion.exhausted
		stamina.focus=quickshot.energy
		stamina.focus_ready=quickshot.ready_to_use
		stamina.queue_redraw()
	ammo.visible=stamina.visible and g.combat.player.armed and not g.combat.mount
	if ammo.visible:
		ammo.text="%s    %d / %d\n%s"%["Rifle" if g.combat.raid.rifle else "Revolver",gun.mag,maxi(0,g.s.ammo-gun.mag),"Reloading…" if gun.reloading() else ("R  Reload    •    Q  Split Second" if g.battle else "Bananas")]
	since+=dt
	flash_time-=dt
	alert.visible=flash_time>0.
	for button in footer.get_children():
		if button is Button:button.visible=not g.landing.opening
	var s=g.s
	var n=g.population()
	var rate="0.1×" if g.battle else ("¼×" if g.third else str(g.speed)+"×")
	clock.text="BANANA COMPANY    •    Week %d   %s    %s"%[s.week,g.clock_text(),"Paused" if g.frozen() else ("Welcome" if g.landing.opening else rate)]
	stats.text="$%d    Wood %d    Stone %d    Metal %d    •    Lv %d    %d / %d XP"%[s.cash,s.wood,s.stone,s.metal,s.level,s.xp,g.goal()]
	conditions.text="People %d   Beds %d   Food %d   Water %d   Joy %d / %d\n%s"%[n,s.beds,s.food,s.water,s.happy,g.need(),g.condition_line()]
	conditions.add_theme_color_override("font_color",Paper.LABEL_RED if s.short_since>=0 else GREEN)
	banner.text=g.status() if g.page!="Ledger" else "Revenue  $%d     Expenses  $%d     Net  $%d"%[s.revenue,s.expenses,s.revenue-s.expenses]
	if sidebar.visible and not g.landing.opening and not g.frozen() and since>1.5 and not pop.visible and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		since=0.
		if not is_instance_valid(sidebar.comparing) and (current!="Hiring" or roster_stamp!=roster_version()):refresh()
