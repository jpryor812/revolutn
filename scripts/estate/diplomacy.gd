extends Control
## Port of the overhead management diplomacy screen (79fd482, scripts/hq/diplomacy.gd).
## Keep the original four columns, harbor and dialogue. Apply live campaign
## transactions through the same validation used by the company ledger.
const Trade=preload("res://scripts/town/company_trade.gd")
const Harbor=preload("res://scripts/overhead/company_visit.gd")
const Print=preload("res://scripts/estate/review.gd")
const Bars=preload("res://scripts/estate/bars.gd")
const Finance=preload("res://scripts/estate/finance.gd")
const TRAITS=["Fleet builder","Financier","Grower"]
const STRATEGIES=[
	"Catalina bids low to fill her ships. She pays extra for shipbuilding supplies.",
	"Rafael protects his margins. He offers credit, buys stone and bargains hard over price.",
	"Marisol expands her farms first. She arranges transfers and trades surplus materials."]
const Paper=Print.Paper
const CREAM=Color("fff5d4")
const GOLD=Color("fad476")
const BRASS=Color("c7994e")
const TEAL=Color("13554a")
const NIGHT=Color("082f2e")
const NAMES={"cash":"Cash now","daily":"Cash per day","wood":"Wood","stone":"Stone","metal":"Metal"}
const HELLO=[
	"If my ships are in port, I’m losing time. Let’s make a deal before the tide turns.",
	"Need a little working capital? Show me how much and when you’ll pay it back.",
	"Looking for a good hand? I know a few people who’d welcome the change of scenery."]
const WELCOME_BACK=[
	"That last deal kept my crews busy. Shall we put another ship to work?",
	"We’ve done business before. What figures did you have in mind today?",
	"Good to see you again. What could our two towns share this day?"]
var g
var index
var firm
var draft=[{},{}]
var term=Trade.TERMS
var view="Trade"
var port=Harbor.new()

var leader=TextureRect.new()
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


var journal
var stamp
var surveying=false

func edge(node,anchors,offsets):
	for k in 4:
		node.set_anchor(k,anchors[k])
		node.set_offset(k,offsets[k])

func empty(parent):
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func frame(parent,anchors,offsets,bg,edge=BRASS,radius=9):
	var node=Panel.new()
	parent.add_child(node)
	self.edge(node,anchors,offsets)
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

func setup(owner_panel,i):
	journal=owner_panel
	g=journal.office.town
	stamp=Trade.ticket(g)
	set_meta("dispose_after_close",true)
	index=i
	firm=g.firms[i]
	invitation=Trade.proposal(g,i)
	if invitation:
		invitation.seen=true
		draft=invitation.draft.duplicate(true)
		term=invitation.term
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame(self,[0,0,1,1],[0,0,0,0],Color("071f1d"),NIGHT,0)
	add_child(port)
	self.edge(port,[0,0,1,.62],[0,0,0,0])
	port.harbor(g,i)
	add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.mouse_filter=MOUSE_FILTER_IGNORE
	leader.texture=Bars.FACES[i-1]
	leader.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	leader.mouse_filter=MOUSE_FILTER_IGNORE
	board.add_child(leader)
	self.edge(leader,[.5,-.04,.5,.36],[-168,0,168,0])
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
	self.edge(wash,[0,.21,1,.52],[0,0,0,0])
	var label=frame(self,[0,0,0,0],[20,18,340,111],Color("082f2eea"),BRASS,7)
	label.tooltip_text=STRATEGIES[i-1]
	var title=caption(label,Trade.NAMES[index],23,GOLD)
	self.edge(title,[0,0,1,0],[0,3,0,36])
	var city=caption(label,Trade.CITIES[i]+"   /   "+TRAITS[i-1],15,CREAM)
	self.edge(city,[0,0,1,0],[0,34,0,59])
	var score=Print.text(label,"Revolution     %d / 25     •     Day %d"%[journal.office.main.estate.league.race.count(i),g.day],14,Color("b7dac9"))
	score.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	self.edge(score,[0,0,1,0],[0,60,0,84])
	nav=Print.box(self,false,7)
	self.edge(nav,[1,0,1,0],[-490,19,-18,60])
	nav.alignment=BoxContainer.ALIGNMENT_END
	survey_button=action(nav,"Visit harbor",survey)
	action(nav,"Espionage",show_info.bind("Espionage"))
	action(nav,"Agreements",show_info.bind("Agreements"))
	action(nav,"Leave",leave)
	var ribbon=frame(board,[.212,.46,.79,.46],[-8,-114,8,-18],Color("082f2ef5"),GOLD,17)
	var seal=Bars.medallion(board,i-1,98)
	self.edge(seal,[.212,.46,.212,.46],[-92,-116,6,-18])
	heading=Print.text(ribbon,"",19,GOLD,Paper.stencil())
	self.edge(heading,[0,0,1,0],[22,10,-15,38])
	speech=Paper.label(greeting(),17,CREAM,Paper.typed(),true)
	ribbon.add_child(speech)
	self.edge(speech,[0,0,1,1],[22,41,-14,-4])
	board.add_child(panel)
	self.edge(panel,[0,.46,1,1],[20,0,-20,-17])
	prompt=frame(self,[.5,1,.5,1],[-275,-70,275,-20],NIGHT)
	var hint=caption(prompt,"Drag to pan    •    Scroll to zoom",16)
	hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	prompt.hide()
	render()
	if invitation:quote()

func greeting():
	return WELCOME_BACK[index-1] if firm.get("deals",0)>0 else HELLO[index-1]

func column(left,right,title,outside):
	var border=frame(panel,[left,0,right,1],[3,0,-3,0 if outside else -74],Color("0a382fee") if outside else Color("072a28f5"),BRASS if outside else Color("568572"),12 if outside else 5)
	var tab=frame(border,[0,0,1,0],[0,0,0,42],TEAL if outside else Color("11483f"),BRASS if outside else Color("568572"),10 if outside else 5)
	var head=caption(tab,title,18 if outside else 16,GOLD if outside else CREAM)
	head.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll=ScrollContainer.new()
	border.add_child(scroll)
	self.edge(scroll,[0,0,1,1],[10,50,-10,-10])
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus=true
	return Print.box(scroll,true,4)

func render():
	empty(panel)
	heading.text=Trade.LEADERS[index]+"   /   "+Trade.NAMES[index]
	if view!="Trade":
		intelligence()
		return
	if invitation:heading.text+="    •    Offer ends Day %d"%invitation.day
	lists=[column(0,.24,Trade.NAMES[index]+" offers",true),column(.76,1,"Your inventory",true)]
	for side in 2:
		var ours=side==1
		var list=lists[side]
		section(list,"FINANCE")
		for key in ["cash","daily"]:option(list,side,key)
		section(list,"MATERIALS")
		for key in ["wood","stone","metal"]:option(list,side,key)
		section(list,"EMPLOYEE TRANSFERS")
		for p in Trade.workers(g,index,ours):
			var b=action(list,"          "+p.name+"  ·  "+p.talent.capitalize()+" "+str(int(p.skills.get(p.talent,1))),change.bind(side,"person",p.id),false,true)
			b.clip_text=true
			b.tooltip_text=p.name+"   •   Transfer value $%d   •   Starts idle in Platanera"%Trade.worth(p)
			b.disabled=draft[side].has("person")
		var offer=column(.50 if ours else .24,.76 if ours else .50,"You give" if ours else "You receive",false)
		if not draft[side]:
			var note=caption(offer,"Choose what to offer   →" if ours else "←   Choose what to request",14,Color("89b4a2"))
			note.custom_minimum_size.y=86
		for key in draft[side]:item(offer,side,key)
	var buttons=Print.box(panel,false,12)
	self.edge(buttons,[.24,1,.76,1],[10,-58,-10,-7])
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
	if key!="daily":
		if side==1:title+="    ·    "+("$" if key=="cash" else "")+str(int(Trade.stock(g,key)))
		elif key=="cash" and key in firm.get("intel",[]):title+="    ·    $%d"%firm.cash
	var b=action(list,"+    "+title,change.bind(side,key,100 if key in ["cash","daily"] else 5),false,true)
	b.disabled=draft[side].has(key) or draft[1-side].has(key)
	if key in Trade.GOODS and key!="cash":
		b.tooltip_text="$%d per unit"%Trade.GOODS[key]
		var icon=Print.Stock.new(key)
		icon.custom_minimum_size=Vector2(31,25)
		icon.size=icon.custom_minimum_size
		icon.position=Vector2(4,5)
		b.add_child(icon)
		b.text="          "+title
		b.clip_text=true
		var price=Print.text(b,"$%d each"%Trade.GOODS[key],13,GOLD)
		self.edge(price,[1,0,1,1],[-93,0,-9,0])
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
			Print.text(details,p.talent.capitalize()+"   •   Lv %d"%p.skills.get(p.talent,1),14,GOLD)
	if key=="daily":
		var duration=Print.box(box,false,6)
		Print.text(duration,"Days",14,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		for days in Finance.TERMS:
			action(duration,str(days),adjust.bind(days,side,"term"),term==days)

func adjust(value,side,key):
	if key=="term":
		term=int(value)
		if draft[1-side].has("cash"): draft[side].daily=Finance.quote(draft[1-side].cash,term,0,side==0)
		render()
	else:draft[side][key]=int(value)
	quote()

func quote():
	var issue=Trade.reason(g,index,draft,term)
	accept.text=submit_title()
	var text=issue if issue else ["I can put that to work. Shall we sign?","The figures balance. Our terms are settled.","That sounds fair to me. Shall we shake on it?"][index-1]
	if not issue and original_offer():text=invitation.line
	for side in 2:
		if draft[side].has("daily") and not issue and not original_offer():
			text+="  %s $%d over %d days."%["I pay" if side==0 else "You pay",draft[side].daily*term,term]
	speech.text=text
	accept.disabled=not draft[0] or not draft[1] or not issue.is_empty()

func original_offer():
	return not invitation.is_empty() and draft==invitation.draft and term==invitation.term

func submit_title():
	if not invitation:return "Propose deal"
	return "Accept offer" if original_offer() else "Counteroffer"

func decline():
	Trade.decline(g,index,stamp)
	stamp=Trade.ticket(g)
	invitation=Trade.proposal(g,index)
	clear_table()
	speech.text="Offer declined."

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
	if Trade.ticket(g)!=stamp or not Trade.sign(g,index,draft,term,stamp):
		quote()
		if Trade.ticket(g)!=stamp: speech.text="Offer changed. Reopen the meeting to review."
		return
	if draft[0].has("person"): journal.office.main.town_world.spawn_worker(g.people.back())
	if draft[0].has("person") or draft[1].has("person"):
		journal.office.main.campaign.community.allocate()
		journal.office.main.town_world.sync()
	stamp=Trade.ticket(g)
	invitation={}
	var installments=draft[0].has("daily") or draft[1].has("daily")
	clear_table()
	speech.text="Signed. Payments start tomorrow. See Agreements." if installments else "Signed. Our inventories have been updated."

func survey():
	surveying=not surveying
	port.anchor_bottom=1. if surveying else .62
	board.visible=not surveying
	prompt.visible=surveying
	survey_button.text="Back to trade" if surveying else "Visit harbor"
	if DisplayServer.get_name()!="headless": port._position_camera()

func show_info(which):
	if surveying:survey()
	view=which
	speech.text=greeting() if view=="Trade" else "Our bids stay sealed. Your contacts can report on our company." if view=="Espionage" else "Daily payments start next day. Any unpaid balance carries forward."
	render()
	if view=="Trade" and (draft[0] or draft[1]):quote()

func intelligence():
	var main=column(.16,.84,view+"   /   "+Trade.NAMES[index],false)
	if view=="Espionage":
		Print.text(main,"Learn the skill, then pay once for live reports on this company.",16,CREAM)
		for key in Trade.INTEL:
			var spec=Trade.INTEL[key]
			var row=Print.box(Print.pad(main,TEAL,12),false)
			var title=Print.text(row,spec[2],17,GOLD,Paper.typed_bold())
			title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			if key in firm.get("intel",[]):
				var value={"staff":str(firm.roster.size()+int(firm.get("specials",0))),"contracts":str(firm.get("cargo",[]).size()+firm.get("voyages",[]).size()),"cash":"$%d"%firm.cash}
				Print.text(row,value[key]+"    •    Reporting",17,CREAM)
			else:
				var ready=g.learned(spec[0])
				action(row,"Fund   $%d"%spec[1] if ready else "Requires "+Trade.Founder.NAMES[spec[0]],unlock.bind(key),true).disabled=not ready or spec[1]>g.money
		Print.text(main,"Your treasury   •   $%d     /     Open Skills with U after leaving the meeting."%g.money,15,CREAM)
	else:
		var found=false
		for a in g.civic.get("agreements",[]):
			if a.firm!=index:continue
			found=true
			Print.text(main,"%s $%d / day    •    %d payments left    •    $%d overdue"%["You pay" if a.ours else "You receive",a.amount,a.left,a.arrears],17,CREAM)
		if not found:caption(main,"No outstanding agreements with this company.",17)
	back=action(panel,"Back to trade",show_info.bind("Trade"),true)
	self.edge(back,[.5,1,.5,1],[-150,-58,150,-7])

func unlock(key):
	if Trade.investigate(g,index,key):render()

func leave():
	journal.office.main.story.card.close()
