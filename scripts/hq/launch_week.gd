extends RefCounted

# Keep one-off story flags with the campaign, separate from recurring scout jobs.
func start(g):
	if g.s.has("launch_week"):return
	g.s.launch_week={"morning":(floori(g.now()/24.)+1)*24.,"cart":"waiting","specialist":false,"lesson":-1,"radio":false}
	g.note("Tomorrow   •   New contracts at 06:00. Watch for scout reports at noon.")

func tick(g):
	if not g.s.has("launch_week") or g.battle or g.mission or g.ui.pop.visible or g.pending:return
	var event=g.s.launch_week
	var hour=g.now()-event.morning
	if hour>=36 and event.cart in ["waiting","offered"]:
		event.cart="missed"
		instructions(g,false)
		return
	if hour>=12 and event.cart=="waiting":
		event.cart="offered"
		g.pause_event("Government supply cart","Four soldiers are escorting radio equipment past the village. Take them on in person and loot the wagon for 30 wood, 30 metal and 15 stone. You have until noon tomorrow.",[
			["Intercept in third person",intercept.bind(g)],["Later   •   Republic → Villages",Callable()]])
		return
	if hour>=20 and not event.specialist:
		event.specialist=true
		event.lesson=0
		g.race.open_contest(false,0)
		var c=g.s.race.cards.front()
		g.race.choose(c.id)
		g.pause_event("A lucky find","Our scout spotted %s, a level %d %s, just outside the village. This one-time find gives us a head start without interrupting normal searches. We have four weeks to make the best offer."%[c.name,c.level,c.role],[
			["Make an offer   •   Show me how",teach.bind(g)],["Later   •   Republic → Recruiting",Callable()]])
		return
	if event.cart in ["looted","missed"] and not event.radio and g.race.powered_towers():
		event.radio=true
		g.note("Radio online   •   Assign one recruiter per tower in Hiring.")

func intercept(g):
	var event=g.s.launch_week
	if event.cart!="offered" or g.battle or g.mission or g.now()>=event.morning+36:return
	event.cart="fight"
	g.close_page()
	g.visit("cart")
	g.fight("cart",4)

func resolve(g,won):
	if g.s.get("launch_week",{}).get("cart")!="fight":return false
	if won:
		g.s.launch_week.cart="loot"
		g.pause_event("Wagon secured","The escort fled. Recover the cargo to power your first recruiting station.",[["Loot cart   •   30 wood, 30 metal, 15 stone",collect.bind(g)]])
	else:
		g.s.launch_week.cart="missed"
		g.leave_site()
		instructions(g,false)
	return true

func collect(g):
	if g.s.launch_week.cart!="loot":return
	g.s.launch_week.cart="looted"
	g.s.wood+=30
	g.s.metal+=30
	g.s.stone+=15
	g.leave_site()
	instructions(g,true)

func instructions(g,won):
	var body="Recovered 30 wood, 30 metal and 15 stone." if won else "The cart got away. Buy missing supplies under Build → Materials."
	body+="\n\nBuild a generator, then a radio tower under Company. Together they cost $340, 15 wood, 19 metal and 10 stone. When construction finishes, assign a recruiter in Hiring."
	g.pause_event("Start radio recruitment",body,[["Build   •   Company",g.build.show_buildings.bind("Company","generator")],["Materials",g.build.show_materials],["Later",Callable()]])

func teach(g):
	g.s.launch_week.lesson=0
	g.show_page("Recruiting")

func draw(g,ui,key):
	if not g.s.has("launch_week"):return
	var event=g.s.launch_week
	if key=="Recruiting" and event.lesson>=0 and not g.s.race.cards.any(func(c):return not c.winner):
		event.lesson=-1
	if key=="Build" and event.cart in ["looted","missed"] and not event.radio and not g.build.materials:
		ui.teach(power.bind(g,ui))

func power(g,ui):
	ui.heading("Start radio recruitment")
	ui.text("One generator powers every radio tower. Each recruiter needs a separate tower and brings in residents independently.")
	for kind in ["generator","radio"]:
		var placed=g.s.buildings.any(func(b):return b.kind==kind and b.hp>0)
		if placed:ui.row(kind.capitalize(),"Ready" if g.sites(kind) else "Under construction")
		else:ui.action("Place "+("radio tower" if kind=="radio" else kind),g.build.choose.bind(kind))
	ui.text("When both are ready, open Settlement → Hiring, assign a recruiter and confirm the jobs.")

func lesson_text(n):
	match n:
		0:return "Beat the other three companies over four weeks. The finder earns 10 points and wins ties. Offer at least $1 a day under Promises to qualify."
		1:return "Pitch three topics a week. Start with your strongest grades. Interest stays hidden until you pitch. Each topic can be used once. Cash on hand tracks your balance through signing."
		_:return "Offer a salary and up to two promises each week. Deposits are lost if another company wins. Save enough for signing day or unpaid promises lose their points."
