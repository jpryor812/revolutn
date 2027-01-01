extends RefCounted
## Company broadsides share the journal's paper, press and fleet engravings.
const Paper=preload("res://scripts/ui/paper.gd")
const Trade=preload("res://scripts/town/company_trade.gd")
const Stock=preload("res://scripts/ui/stock_plate.gd")
## Daily adaptation of the original company_print.week (79fd482).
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

static func line(parent,label,value,ink=FOREST):
	var pair=box(parent,false,15)
	text(pair,label,16,Paper.INK).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	text(pair,value,17,ink,Paper.typed_bold())


static func snapshot(g):
	return {"cash":g.t.money,"grown":g.t.crates_grown(),"people":g.t.present().size(),"pieces":g.m.build_grid.all_pieces().size(),"earned_ids":g.league.race.state.marks[0].duplicate(),"marks":g.league.race.count(0)}

static func show_day(g):
	# Capture the previous day's wire before opening the report. The normal
	# deferred morning listener ignores this day once briefing has been saved.
	g.m.updates._morning(g.t.day)
	g.m.objectives._update()
	var now=snapshot(g)
	var old=g.state.get("baseline",now)
	var income=0
	var spending=0
	for entry in g.t.ledger:
		if entry.day!=g.t.day-1: continue
		if entry.amount>0: income+=entry.amount
		else: spending-=entry.amount
	var r={"population":now.people,"change":now.people-old.people,"built":now.pieces-old.pieces,"marks":now.marks,"gain":now.marks-old.marks,"earned":income,"spent":spending,"net":now.cash-old.cash,"cash":now.cash,"grown":now.grown-old.grown,"stored":g.t.storage_used(),"sea":g.t.trade.voyages.reduce(func(n,trip):return n+int(trip.get("good",0)),0)}
	# Old saves stored totals only. The race appends new IDs in earning order.
	var previous=old.get("earned_ids",now.earned_ids.slice(0,old.marks))
	r.unlocked=now.earned_ids.filter(func(k):return k not in previous)
	r.promotions=g.state.get("promotions",[]).duplicate()
	g.state.promotions=[]
	g.state.baseline=now
	g.m.updates.hide()
	g.m.hud.hide()
	g.m.story.wire.get_parent().hide()
	g.m.survivor.first_person=false
	g.m.story.card.open(func(): return {"title":"Day %d"%g.t.day,"plain":true,"tilt":0.,"width":860.,"items":[{"custom":report.bind(g,r)},{"text":"Next   •   Banana Land Gazette","do":gazette.bind(g)}],"close":"Skip to village"},finish.bind(g))

static func report(_act,g,r):
	var paper=box(null,true,10)
	paper.custom_minimum_size.x=734
	var mast=box(paper,false)
	text(mast,"Day %d   /   Closing report"%(g.t.day-1),24,FOREST,Paper.stencil()).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	text(mast,"DAY %d    •    MORNING"%g.t.day,16,MUTED,Paper.plate())
	var row=box(paper,false,9)
	for item in [["farm","Harvested",r.grown],["Shipping","Crates at sea",r.sea],["crates","In storage",r.stored]]:
		var group=box(pad(row,Color("ebdfbd")),false,10)
		group.add_child(Stock.new(item[0]))
		var column=box(group,true,0)
		text(column,item[1],14,MUTED)
		text(column,int(item[2]),24,FOREST,Paper.typed_bold())
	var columns=box(paper,false,10)
	var money=box(pad(columns,Color("fff9e7"),16))
	line(money,"Cash received",Paper.dollars(r.earned))
	line(money,"Spending",Paper.dollars(r.spent),RED)
	money.add_child(HSeparator.new())
	line(money,"Net cash flow",Paper.dollars(r.net),RED if r.net<0 else FOREST)
	line(money,"Cash on hand",Paper.dollars(r.cash))
	var town=box(pad(columns,Color("fff9e7"),16))

	line(town,"Achievements","%d / 25  (%+d)"%[r.marks,r.gain])
	line(town,"Residents","%d (%+d)"%[r.population,r.change])
	line(town,"Buildings","%+d"%r.built)
	if g.state.history: text(town,g.state.history[0][0],14)
	if r.unlocked:
		var medals=box(pad(paper,Color("deeddf"),10),true,3)
		text(medals,"ACHIEVEMENTS EARNED",14,FOREST,Paper.plate())
		for k in r.unlocked:
			var goal=g.league.race.GOALS[k]
			var words={6:"First successful defense",10:"First paid order",11:"First auction won",20:"16 banana trees planted"}
			line(medals,g.league.race.GROUPS[int(k)/5],words.get(int(k),"%s   ·   %d"%goal))
	var watch=g.state.get("last_watch",{})
	if watch.get("day",0)==g.t.day-1 and watch:
		text(paper,watch.headline,15,FOREST)
		if watch.impact: text(paper,watch.impact,15,RED)
	if r.get("promotions",[]):
		text(paper,"Promoted   •   "+", ".join(r.promotions.slice(0,2))+("   +%d more"%(r.promotions.size()-2) if r.promotions.size()>2 else ""),15,FOREST)
	text(paper,"TODAY   /   T for next task",15,FOREST,Paper.typed_bold())
	for task in g.Turn.actions(g).values(): text(paper,"•   "+task,15,Paper.INK)
	text(paper,"•   Defend the plaza, then collect loot and end the day.",15,Paper.INK)
	return paper

static func finish(g):
	g.m.hud.show()
	g.m.story.wire.get_parent().show()
	g.m.updates.show_todo()

static func gazette(g):
	g.m.story.card.open(func(): return {"title":"Morning edition","paper":"newsprint","plain":true,"tilt":0.,"width":860.,"items":[{"custom":news.bind(g)}],"close":"Return to village"},finish.bind(g))

static func news(_act,g):
	var paper=box(null,true,9)
	paper.custom_minimum_size.x=734
	masthead(paper,g.t.day)
	var local=g.t.civic.get("briefing",{}).get("results",[]).duplicate()
	if g.state.history: local.append(g.state.history[0][0])
	if g.damage.has_damage(): local.append(g.damage.summary())
	var ports=g.MorningNews.Exchange.Events.dispatches(g.t,g.t.day).duplicate()
	for offer in g.t.trade.offers:
		if offer.get("emergency",false): ports.push_front("Urgent order • %d crates for %s"%[offer.crates,offer.city])
	if g.state.get("report_day",0)==g.t.day:
		for report in g.state.news.split("\n",false):
			local.push_front(report.get_slice("   •   ",0))
	var firms=g.state.get("paper",{}).get("moves",[]).duplicate()
	for report in g.t.civic.get("briefing",{}).get("news",[]):
		if report is String and report not in local and report not in firms and "Cash change" not in report:
			if "Review " in report or "Next task" in report or " went to " in report: continue
			var story=report.get_slice("\n",0).get_slice(". ",0)
			if "found " in story and local.any(func(line): return story.contains(str(line))): continue
			var section=local
			for firm in Trade.NAMES.slice(1):
				if firm in story:
					section=firms
					break
			if story not in section: section.append(story)
	if not ports:
		for offer in g.t.trade.offers.slice(0,2):
			ports.append("%s seeks %d crates   •   %s per crate"%[offer.city,offer.crates,g.MorningNews.Exchange.caption(offer)])
	var sections=[["Ports & Trade",ports],["Local Affairs",local],["Company Wire",firms]]
	var lead=ports if ports else local if local else firms
	if lead:
		var banner=headline(paper,lead.pop_front(),34,true)
		banner.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		rule(paper,2)
	sections=sections.filter(func(section):return section[1].size()>0)
	var content=box(paper,false,14)
	for i in sections.size():
		var section=sections[i]
		if i:
			var divider=ColorRect.new()
			divider.custom_minimum_size.x=1
			divider.color=INK
			content.add_child(divider)
		var column=box(content,true,8)
		text(column,section[0].to_upper(),15,INK,Paper.plate()).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		rule(column,1)
		for j in mini(4,section[1].size()):
			if j: rule(column,1,Color("aaaaaa"))
			headline(column,section[1][j],21 if j==0 else 18,j==0)
	return paper

const INK=Color("151515")
static func rule(parent,height,color=INK):
	var bar=ColorRect.new()
	bar.custom_minimum_size.y=height
	bar.color=color
	parent.add_child(bar)

static func masthead(parent,day):
	var mast=box(parent,true,3)
	rule(mast,3)
	rule(mast,1)
	var name_font=Paper._font("gazette",PackedStringArray(["Cloister Black","Old English Text MT","Bodoni 72","Times New Roman","Liberation Serif"]),800)
	text(mast,"Banana Land Gazette",57,INK,name_font).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	rule(mast,1)
	var issue=box(mast,false)
	for caption in ["DAILY   •   No. %d"%day,"PUERTO PLATANERA   —   1910","MORNING EDITION"]:
		var l=text(issue,caption,14,INK,Paper.plate())
		l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		l.horizontal_alignment=[0,1,2][l.get_index()]
	rule(mast,2)

static func headline(parent,story,points,bold=false):
	var font=Paper._font("news_bold" if bold else "news",PackedStringArray(["Times New Roman","Georgia","Liberation Serif"]),700 if bold else 400)
	var words=str(story).get_slice("\n",0).replace("   •   "," — ").replace(" • "," — ").trim_suffix(".")
	var l=text(parent,words,points,INK,font)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x=120
	l.tooltip_text=str(story)
	l.mouse_filter=Control.MOUSE_FILTER_PASS
	return l
