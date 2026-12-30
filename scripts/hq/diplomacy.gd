extends Control
## The harbor and leader stay alive as terms change. Only the four lists
## refresh, preserving the camera position and the negotiation in progress.
const Trade=preload("res://scripts/hq/company_trade.gd")
const Firms=Trade.Firms
const Face=Trade.Portrait
const Harbor=preload("res://scripts/hq/company_harbor.gd")
const Print=preload("res://scripts/hq/company_print.gd")
const Paper=Print.Paper
const CREAM=Color("fff5d4")
const GOLD=Color("fad476")
const BRASS=Color("c7994e")
const TEAL=Color("13554a")
const NIGHT=Color("082f2e")
const NAMES={"cash":"Cash now","weekly":"Cash per week","wood":"Wood","stone":"Stone","metal":"Metal"}
const HELLO=[
	"If my ships are in port, I’m losing time. Let’s make a deal before the tide turns.",
	"Need a little working capital? Show me how much and when you’ll pay it back.",
	"Looking for a good hand? I know a few people who’d welcome the change of scenery."]
const WELCOME_BACK=[
	"That last deal kept my crews busy. Shall we put another ship to work?",
	"We’ve done business before. What figures did you have in mind today?",
	"Good to see you again. What could our two towns share this week?"]
var g
var index
var firm
var draft=[{},{}]
var term=Trade.TERMS
var view="Trade"
var port=Harbor.new()
var estate_changed=false
var leader=Face.new()
var board=Control.new()
var panel=Control.new()
var speech
var heading
var nav
var accept
var lists=[]
var prompt
var back
var survey_button
var invitation={}

static func profile(i):
	var tint=Color(Firms.FLAGS[i])
	tint.a=.80
	return {"name":Firms.LEADERS[i],"rival":i,"look":[0,1,3][i],"livery":tint}

static func medallion(parent,i,diameter):
	var rim=PanelContainer.new()
	rim.custom_minimum_size=Vector2.ONE*diameter
	rim.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	rim.clip_children=CanvasItem.CLIP_CHILDREN_AND_DRAW
	rim.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rim.add_theme_stylebox_override("panel",Paper.sheet(Color(Firms.FLAGS[i]),GOLD,2,2,diameter/2))
	parent.add_child(rim)
	var face=Face.new()
	face.person=profile(i)
	rim.add_child(face)
	return rim

static func badge(ui,i):
	var btn=Button.new()
	btn.name="Rival%d"%i
	btn.custom_minimum_size=Vector2(298,48)
	btn.add_theme_stylebox_override("normal",Paper.sheet(Color("103f37f8"),BRASS,1,0,6))
	btn.add_theme_stylebox_override("hover",Paper.sheet(TEAL,GOLD,2,0,6))
	btn.add_theme_stylebox_override("pressed",Paper.sheet(NIGHT,BRASS,2,0,6))
	btn.pressed.connect(ui.open_trade.bind(i))
	btn.focus_mode=Control.FOCUS_NONE
	btn.tooltip_text=Firms.LEADERS[i]+"   /   "+Firms.CITIES[i]+"\n"+Firms.STRATEGIES[i]+"\nTrade, visit harbor or fund espionage"
	var medal=medallion(btn,i,42)
	medal.position=Vector2(5,3)
	var title=Print.text(btn,ui.g.s.rivals[i].name,15,CREAM,Paper.typed_bold())
	title.position=Vector2(54,3)
	var mail=Print.text(btn,"OFFER",11,NIGHT,Paper.typed_bold())
	mail.name="Offer"
	mail.position=Vector2(186,2)
	mail.add_theme_stylebox_override("normal",Paper.sheet(GOLD,BRASS,1,2,4))
	mail.hide()
	var score=Print.text(btn,"",15,GOLD,Paper.typed_bold())
	score.name="Score"
	score.position=Vector2(225,3)
	score.size=Vector2(64,22)
	score.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var intel=Print.text(btn,"",12,Color("b5ddcc"),ThemeDB.fallback_font)
	intel.name="Intel"
	intel.position=Vector2(54,24)
	return btn

func frame(parent,anchors,offsets,bg,edge=BRASS,radius=9):
	var node=Panel.new()
	parent.add_child(node)
	g.ui.edge(node,anchors,offsets)
	node.add_theme_stylebox_override("panel",Paper.sheet(bg,edge,2,0,radius))
	return node

func caption(parent,title,points,ink=CREAM):
	var label=Print.text(parent,title,points,ink,Paper.stencil())
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	return label

func action(parent,title,cb,emphasis=false,flat=false):
	var b=Button.new()
	parent.add_child(b)
	b.text=title
	b.pressed.connect(cb)
	b.custom_minimum_size.y=36
	b.add_theme_font_override("font",Paper.typed_bold())
	b.add_theme_font_size_override("font_size",15)
	b.add_theme_color_override("font_color",NIGHT if emphasis else CREAM)
	b.add_theme_color_override("font_hover_color",NIGHT)
	b.add_theme_color_override("font_pressed_color",NIGHT)
	b.add_theme_color_override("font_disabled_color",Color("a2b8a9"))
	b.add_theme_stylebox_override("normal",Paper.sheet(Color.TRANSPARENT if flat else GOLD if emphasis else TEAL,BRASS,0 if flat else 1,9,6))
	b.add_theme_stylebox_override("hover",Paper.sheet(GOLD,CREAM,1,9,6))
	b.add_theme_stylebox_override("pressed",Paper.sheet(BRASS,CREAM,1,9,6))
	b.add_theme_stylebox_override("disabled",Paper.sheet(NIGHT,Color("457463"),1,9,6))
	if flat:b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	return b

func setup(game,i):
	g=game
	index=i
	firm=g.s.rivals[i]
	invitation=Trade.proposal(g.s,i)
	if invitation:
		invitation.seen=true
		draft=invitation.draft.duplicate(true)
		term=invitation.term
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame(self,[0,0,1,1],[0,0,0,0],Color("071f1d"),NIGHT,0)
	add_child(port)
	g.ui.edge(port,[0,0,1,.62],[0,0,0,0])
	port.setup(g,i)
	add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.mouse_filter=MOUSE_FILTER_IGNORE
	leader.person=profile(i)
	leader.framing="leader"
	leader.live=true
	board.add_child(leader)
	g.ui.edge(leader,[.5,.02,.5,.54],[-218,0,218,0])
	leader.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var wash=TextureRect.new()
	board.add_child(wash)
	var gradient=GradientTexture2D.new()
	gradient.fill_from=Vector2.ZERO
	gradient.fill_to=Vector2.DOWN
	gradient.gradient=Gradient.new()
	gradient.gradient.colors=PackedColorArray([Color("021d1800"),Color("071f1d")])
	wash.texture=gradient
	wash.mouse_filter=MOUSE_FILTER_IGNORE
	g.ui.edge(wash,[0,.30,1,.62],[0,0,0,0])
	var label=frame(self,[0,0,0,0],[20,18,340,111],Color("082f2eea"),BRASS,7)
	label.tooltip_text=Firms.STRATEGIES[i]
	var title=caption(label,firm.name,23,GOLD)
	g.ui.edge(title,[0,0,1,0],[0,3,0,36])
	var city=caption(label,Firms.CITIES[i]+"   /   "+Firms.TRAITS[i],15,CREAM)
	g.ui.edge(city,[0,0,1,0],[0,34,0,59])
	var score=Print.text(label,"Revolution     %d / 25     •     Week %d"%[firm.score,g.s.week],14,Color("b7dac9"))
	score.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	g.ui.edge(score,[0,0,1,0],[0,60,0,84])
	nav=Print.box(self,false,7)
	g.ui.edge(nav,[1,0,1,0],[-490,19,-18,60])
	nav.alignment=BoxContainer.ALIGNMENT_END
	survey_button=action(nav,"Visit harbor",survey)
	action(nav,"Espionage",show_info.bind("Espionage"))
	action(nav,"Agreements",show_info.bind("Agreements"))
	action(nav,"Leave",leave)
	var ribbon=frame(board,[.212,.46,.79,.46],[-8,-114,8,-18],Color("082f2ef5"),GOLD,17)
	var seal=medallion(board,i,98)
	g.ui.edge(seal,[.212,.46,.212,.46],[-92,-116,6,-18])
	heading=Print.text(ribbon,"",19,GOLD,Paper.stencil())
	g.ui.edge(heading,[0,0,1,0],[22,10,-15,38])
	speech=Paper.label(greeting(),17,CREAM,Paper.typed(),true)
	ribbon.add_child(speech)
	g.ui.edge(speech,[0,0,1,1],[22,41,-14,-4])
	board.add_child(panel)
	g.ui.edge(panel,[0,.46,1,1],[20,0,-20,-17])
	prompt=frame(self,[.5,1,.5,1],[-275,-70,275,-20],NIGHT)
	var hint=caption(prompt,"Drag or WASD to pan    •    Scroll to zoom",16)
	hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	prompt.hide()
	render()
	if invitation:quote()

func greeting():
	return WELCOME_BACK[index] if firm.get("deals",0)>0 else HELLO[index]

func column(left,right,title,outside):
	var border=frame(panel,[left,0,right,1],[3,0,-3,0 if outside else -74],Color("0a382fee") if outside else Color("072a28f5"),BRASS if outside else Color("568572"),12 if outside else 5)
	var tab=frame(border,[0,0,1,0],[0,0,0,42],TEAL if outside else Color("11483f"),BRASS if outside else Color("568572"),10 if outside else 5)
	var head=caption(tab,title,18 if outside else 16,GOLD if outside else CREAM)
	head.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll=ScrollContainer.new()
	border.add_child(scroll)
	g.ui.edge(scroll,[0,0,1,1],[10,50,-10,-10])
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	return Print.box(scroll,true,4)

func render():
	g.ui.empty(panel)
	heading.text=Firms.LEADERS[index]+"   /   "+firm.name
	if view!="Trade":
		intelligence()
		return
	if invitation:heading.text+="    •    Offer ends Week %d"%invitation.week
	lists=[column(0,.24,firm.name+" offers",true),column(.76,1,"Your inventory",true)]
	for side in 2:
		var ours=side==1
		var list=lists[side]
		section(list,"FINANCE")
		for key in ["cash","weekly"]:option(list,side,key)
		section(list,"MATERIALS")
		for key in ["wood","stone","metal"]:option(list,side,key)
		section(list,"EMPLOYEE TRANSFERS")
		for p in Trade.workers(g,index,ours):
			var b=action(list,"          "+p.name+"  ·  "+p.role.capitalize()+" "+str(int(p.level)),change.bind(side,"person",p.id),false,true)
			b.clip_text=true
			b.tooltip_text=p.name+"   •   Transfer value $%d   •   Starts idle in Platanera"%Trade.worth(p)
			b.disabled=draft[side].has("person")
			var face=Face.new()
			face.person=p
			face.position=Vector2(0,1)
			face.size=Vector2(32,32)
			b.add_child(face)
		var offer=column(.50 if ours else .24,.76 if ours else .50,"You give" if ours else "You receive",false)
		if not draft[side]:
			var note=caption(offer,"Choose what to offer   →" if ours else "←   Choose what to request",14,Color("89b4a2"))
			note.custom_minimum_size.y=86
		for key in draft[side]:item(offer,side,key)
	var buttons=Print.box(panel,false,12)
	g.ui.edge(buttons,[.24,1,.76,1],[10,-58,-10,-7])
	if invitation:
		action(buttons,"Decline",decline).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		action(buttons,"Restore offer",restore_offer).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	else:
		action(buttons,"Clear table",clear_table).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	accept=action(buttons,submit_title(),submit,true)
	accept.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	accept.disabled=not draft[0] or not draft[1]

func section(parent,title):
	var line=Print.text(parent,"  "+title,13,GOLD,Paper.typed_bold())
	line.add_theme_stylebox_override("normal",Paper.sheet(Color("205848"),Color.TRANSPARENT,0,6,2))

func option(list,side,key):
	var title=NAMES[key]
	if key!="weekly":
		if side==1:title+="    ·    "+("$" if key=="cash" else "")+str(int(g.s[key]))
		elif key=="cash" and key in firm.intel:title+="    ·    $%d"%firm.cash
	var b=action(list,"+    "+title,change.bind(side,key,100 if key in ["cash","weekly"] else 5),false,true)
	b.disabled=draft[side].has(key) or draft[1-side].has(key)
	if key in Trade.GOODS and key!="cash":
		b.tooltip_text="$%d per unit"%Trade.GOODS[key]
		var icon=Print.Stock.new(key)
		icon.custom_minimum_size=Vector2(31,25)
		icon.size=icon.custom_minimum_size
		icon.position=Vector2(4,5)
		b.add_child(icon)
		b.text="          "+title
		var price=Print.text(b,"$%d each"%Trade.GOODS[key],13,GOLD)
		g.ui.edge(price,[1,0,1,1],[-93,0,-9,0])
		price.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		price.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		b.mouse_entered.connect(func():price.add_theme_color_override("font_color",NIGHT))
		b.mouse_exited.connect(func():price.add_theme_color_override("font_color",GOLD))

func amount(parent,n,limit,cb):
	var field=SpinBox.new()
	field.min_value=1
	field.max_value=limit
	field.value=n
	field.custom_minimum_size.x=105
	field.value_changed.connect(cb)
	parent.add_child(field)
	return field

func item(list,side,key):
	var box=Print.box(Print.pad(list,TEAL,9),true,4)
	var strip=Print.box(box,false,5)
	var n=draft[side][key]
	var what=NAMES.get(key,"")
	if key=="person":
		var p=Trade.person(g,index,side==1,n)
		what=p.name+"   ·   $%d"%Trade.worth(p) if p else "Unavailable"
	var title=Print.text(strip,what,16,CREAM,Paper.typed_bold())
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title.clip_text=true
	title.tooltip_text=what
	title.mouse_filter=Control.MOUSE_FILTER_PASS
	title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if key!="person":
		var field=amount(strip,n,999999,adjust.bind(side,key))
		field.name=key
	action(strip,"×",change.bind(side,key,0),false,true).tooltip_text="Remove from the agreement"
	if key=="person":
		var p=Trade.person(g,index,side==1,n)
		if p:
			var details=Print.box(box,false,5)
			var portrait=Face.new()
			portrait.person=p
			portrait.custom_minimum_size=Vector2(46,46)
			details.add_child(portrait)
			Print.text(details,p.role.capitalize()+"   •   Lv %d"%p.level,14,GOLD)
	if key=="weekly":
		var duration=Print.box(box,false,6)
		Print.text(duration,"Weeks",14,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		amount(duration,term,30,adjust.bind(side,"term")).name="Term"

func adjust(value,side,key):
	if key=="term":term=int(value)
	else:draft[side][key]=int(value)
	quote()

func quote():
	var issue=Trade.reason(g,index,draft,term)
	accept.text=submit_title()
	var text=issue if issue else ["I can put that to work. Shall we sign?","The figures balance. Our terms are settled.","That sounds fair to me. Shall we shake on it?"][index]
	if not issue and original_offer():text=invitation.line
	for side in 2:
		if draft[side].has("weekly") and not issue and not original_offer():
			text+="  %s $%d over %d weeks."%["I pay" if side==0 else "You pay",draft[side].weekly*term,term]
	speech.text=text
	accept.disabled=not draft[0] or not draft[1] or (original_offer() and not issue.is_empty())

func original_offer():
	return not invitation.is_empty() and draft==invitation.draft and term==invitation.term

func submit_title():
	if not invitation:return "Propose deal"
	return "Accept offer" if original_offer() else "Counteroffer"

func decline():
	g.s.erase("proposal")
	invitation={}
	clear_table()
	leader.speak(false)
	speech.text=["I’ll try the next port, then.","Very well. I’ll close the books on this one.","Another week, perhaps. Our door is always open."][index]

func restore_offer():
	draft=invitation.draft.duplicate(true)
	term=invitation.term
	render()
	quote()

func change(side,key,n):
	if n:draft[side][key]=n
	else:draft[side].erase(key)
	render()
	quote()

func clear_table():
	draft=[{},{}]
	term=Trade.TERMS
	speech.text=greeting()
	render()

func submit():
	var result=Trade.sign(g,index,draft,term)
	leader.speak(result)
	if result:
		invitation={}
		estate_changed=estate_changed or draft[0].has("person") or draft[1].has("person")
		var reply=["Signed. The tide waits for no one! ","Signed and entered in my ledger. ","We have a deal, neighbor. "][index]
		if draft[0].has("person"):reply+="Assign your new employee in Hiring. "
		if draft[0].has("weekly") or draft[1].has("weekly"):
			reply+="Payments begin next week. Track them under Agreements."
		else:reply+="Our inventories have been updated."
		clear_table()
		speech.text=reply
	else:quote()

func survey():
	if estate_changed:
		estate_changed=false
		remove_child(port)
		port.queue_free()
		port=Harbor.new()
		add_child(port)
		move_child(port,1)
		g.ui.edge(port,[0,0,1,.62],[0,0,0,0])
		port.setup(g,index)
	port.frame_view(not port.survey)
	port.anchor_bottom=1. if port.survey else .62
	board.visible=not port.survey
	prompt.visible=port.survey
	survey_button.text="Back to trade" if port.survey else "Visit harbor"

func show_info(which):
	if port.survey:survey()
	view=which
	speech.text=greeting() if view=="Trade" else "Our bids stay sealed. Your contacts can report on our company." if view=="Espionage" else "Weekly payments start next week. Any unpaid balance carries forward."
	render()
	if view=="Trade" and (draft[0] or draft[1]):quote()

func intelligence():
	var main=column(.16,.84,view+"   /   "+firm.name,false)
	if view=="Espionage":
		Print.text(main,"Learn the skill, then pay once for live reports on this company.",16,CREAM)
		for key in Trade.INTEL:
			var spec=Trade.INTEL[key]
			var row=Print.box(Print.pad(main,TEAL,12),false)
			var title=Print.text(row,spec[2],17,GOLD,Paper.typed_bold())
			title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			if key in firm.intel:
				var value={"staff":str(firm.staff+firm.specials),"contracts":str(Firms.active(firm)),"cash":"$%d"%firm.cash}
				Print.text(row,value[key]+"    •    Reporting",17,CREAM)
			else:
				var ready=Trade.Founder.owned(g.s,spec[0])
				action(row,"Fund   $%d"%spec[1] if ready else "Requires "+Trade.Founder.NAMES[spec[0]],unlock.bind(key),true).disabled=not ready or spec[1]>g.s.cash
		Print.text(main,"Your treasury   •   $%d     /     Open Skills with U after leaving the meeting."%g.s.cash,15,CREAM)
	else:
		var found=false
		for a in g.s.agreements:
			if a.firm!=index:continue
			found=true
			Print.text(main,"%s $%d / week    •    %d payments left    •    $%d overdue"%["You pay" if a.ours else "You receive",a.amount,a.left,a.arrears],17,CREAM)
		if not found:caption(main,"No outstanding agreements with this company.",17)
	back=action(panel,"Back to trade",show_info.bind("Trade"),true)
	g.ui.edge(back,[.5,1,.5,1],[-150,-58,150,-7])

func unlock(key):
	if Trade.investigate(g,index,key):render()

func _input(event):
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if port.survey:survey()
		elif view!="Trade":show_info("Trade")
		else:leave()

func leave():
	g.ui.pop.remove_child(self)
	g.ui.pop.get_child(0).show()
	g.ui.pop.hide()
	g.ui.rival_bar()
	g.ui.refresh()
	g.next_event()
	queue_free()
