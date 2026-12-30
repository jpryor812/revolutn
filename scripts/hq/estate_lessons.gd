extends RefCounted
const Payroll=preload("res://scripts/hq/payroll.gd")
const EstateTime=preload("res://scripts/hq/estate_time.gd")
## Lessons use the estate clock and the actual roster. For roles with a base
## output per person, show headcount explicitly as well as combined skill.
const JOBS={
	"farmer":["Picking • crates per week","Pick fruit and drive carts. Picking capacity is 65 crates per worker per week plus 15 per level. Distance and farm bonuses change the actual rate. Higher levels shorten cart trips. Once the crew can pick the whole crop, extra pickers add no fruit."],
	"builder":["Construction speed","Builders share a queue for structures, repairs, roads and clearing. The first builder starts work at 100% plus 5% per level. Further levels add 5% each. Each week provides 24 work hours. Double speed completes 48 hours of work. Each tree or rock has a fixed yield."],
	"guard":["Shooting accuracy","Each level adds 1 defense. Accuracy starts at 25% and rises by 5 points per level. Guards fire independently and carry their own ammunition. Turrets use stored bananas. A watchtower adds 2 defense plus the guard’s level and gives two hours’ warning when staffed. A staffed Gatling adds 2 defense."],
	"scout":["Weeks per later search","Assign a scout. Click a scout’s name to switch between village and specialist searches. Each first search takes 3 weeks. Later searches take 12 weeks at level 1. Each extra level saves half a week. Scouts also report events every other week. We’ll cover villages and specialists later in this tutorial."],
	"salesperson":["Shipping price and volume","Click a salesperson’s name to choose Shipping or an open stand. Shipping staff negotiate larger orders at better prices. Each level adds 1% to both quantity and price on new exclusive offers, averaged over seven weeks. At week’s end a banana stand sells stored fruit directly to local customers. Each crate supplies 30 bananas. Local demand limits sales. Each clerk sells up to five crates a week at level 1, plus one per extra level."],
	"botanist":["Weeks for a common variety","Botanists work together in one lab. The four tiers start at 30, 40, 50 and 60 weeks. Each botanist saves 3 weeks per level above level 1. Two level 3 botanists save 12 weeks together. Minimum one week. Switching projects keeps progress."],
	"recruiter":["Weeks between arrivals","Each recruiter needs a separate radio tower powered by a generator. They work independently. Four level 1 recruiters bring four citizens every seven weeks, each on their own schedule. Each level above 1 saves a third of a week per arrival. Recruiters also help you compete for specialists."]
}
var review=-1
# Keep help on the same sheet as the decision, with a direct route to the
# next page. Tutorial pledges and purchases never depend on opening help.
const HELP={
	"Ledger":"The week’s projected profit is revenue less expenses. Cash includes the previous balance. Signing a contract changes the forecast. The money comes back when the ship returns.",
	"Production":"Choose Improve to expand a section below the forecast. Vehicles need one farmer each. Read down each week. Add picked fruit and incoming crates to opening stock, then subtract local use, spoilage and exports. Closing stock becomes next week’s opening stock. Only fruit your crew can pack and store enters inventory.",
	"Research":"Trace the branches from Gros Michel. Staffing determines the weeks needed for each variety. Click a gold variety to study it or a green one to plant. A child needs every connected parent.",
	"Shipping":"A convoy must carry the whole order in one sailing. When you pass, the other three firms can bid next week. Their declined offers come to you. Lowest price wins, ties are random and every win is binding. Without bids the offer expires. Use the blue row to preview bids. A sailing frees a planning slot and warehouse space. Bid history shows winning prices and your own bids after closing. Compare the listed terms with your crew’s negotiated price and crate count. The calendar shows when the ships leave and when they return with payment. Fleet shows ships and Operations → Vehicles shows the route to the dock.",
	"Fleet":"Compare each ship’s hold, travel time, upkeep and ports. Hover or focus Buy for a five-week comparison using your signed orders. The chart shows reachable ports and current voyages.",
	"Hiring":"A check marks the current assignment. Hover over a job to compare the change. Every cell shows output, skill level and weekly wage. Click a column for level tables. Click a scout or salesperson’s name to switch duties. Confirm to start a one-week shift. Drivers come from the farming crew.",
	"Settlement":"Watch the shortages and departure deadline. Each building adds its service only when finished. Citizen requests can add happiness. Shops use surplus crates at week’s end.",
	"Build":"Buy supplies in Materials. Choose a building and point to a site in either view. Red means the site is blocked. Clear land first if trees or stone occupy it. Check the resource return and builder time before committing.",
	"Defense":"Check the approaching force, ammunition and wounded residents. Put guards on the threatened route. You and your turrets share bananas. Guards bring their own ammunition for handheld weapons. Use E to help a downed worker before they are captured.",
	"Villages":"Scouts locate villages and specialists. Pledge goods and money, then win the defense. Each partner receives a share of gross contract sales. Collect their output with a vehicle.",
	"Recruiting":"Radio operators attract residents. Specialists compare salary, pitches, promises and company strengths over four weeks. Check standings before the deadline. The winning salary becomes a weekly cost.",
	"Competition":"Compare revolutionary milestones out of 25. Select a leader in overhead view to trade, fund espionage or visit a rival harbor. Trade transfers goods and employees immediately. Weekly payments begin next week. A rival approaching the palace can finish the campaign first.",
	"Republic":"Earn 20 achievements, including three in each category, and reserve $500,000 for the palace assault. Your active residents fight alongside you.",
	"History":"Check pending work and deliveries, then read recent events in the company wire. Open the work queue to adjust construction and repairs."
}
var guiding=false

func guide(g):
	guiding=not guiding
	g.ui.scroll.scroll_vertical=0
	g.ui.refresh.call_deferred()

func next_guide(g,page):
	g.ui.scroll.scroll_vertical=0
	g.show_page(page)

func explain(g,ui,key):
	if key=="Logistics":key="Production"
	if not guiding or not HELP.has(key):return
	var names={"Production":"Operations","Research":"Research lab"}
	var pages=HELP.keys()
	var index=pages.find(key)
	ui.heading("Journal guide   •   %s     %d / %d"%[names.get(key,key),index+1,pages.size()])
	ui.text(HELP[key])
	var options=[["Close guide",guide.bind(g)]]
	if index>0:options.push_front(["Back   •   "+names.get(pages[index-1],pages[index-1]),next_guide.bind(g,pages[index-1])])
	if index+1<pages.size():options.append(["Next   •   "+names.get(pages[index+1],pages[index+1]),next_guide.bind(g,pages[index+1])])
	ui.buttons(options)


func effect(role,level,count):
	match role:
		"farmer":return str(count*65+level*15)
		"builder":return "%d%%"%(100+5*level)
		"guard":return "%d%%"%(20+5*level)
		"scout":return EstateTime.days(288-12*(level-1))
		"salesperson":return "+%d%%"%level
		"botanist":return "%d wk"%EstateTime.research_days(level,1,count)
		"recruiter":return EstateTime.days(168-8*(level-1))

func step_job(g,index):
	var reviewing=index>=0 and index<JOBS.size()
	if g.landing.stage=="hiring" and g.s.get("job_lesson",0)<7:
		g.s.erase("preview_roster")
		g.s.erase("job_review")
		g.s.job_lesson=index if reviewing else 7
	else:review=index if reviewing else -1
	g.ui.scroll.scroll_vertical=0

func current_team(g,role):
	if not g.workers(role):return "No workers assigned"
	match role:
		"farmer":
			var r=g.economy.insights
			return "%d base → %d after travel   •   %d reachable / week"%[r.base,floori(r.farm),floori(r.crop)]
		"builder":return "%.2f work hours / hour"%g.build.rate(role)
		"salesperson":return "+%.1f%% on the next offers"%g.town.sales_bonus()
		"botanist":return g.town.research_eta()

func lesson(g,ui):
	var intro=g.landing.stage=="hiring" and g.s.get("job_lesson",0)<7
	var i=g.s.get("job_lesson",0) if intro else review
	if i<0 or i>=JOBS.size():return false
	var role=g.ROLES[i+1]
	var info=JOBS[role]
	ui.heading("Hiring    %d / 7     •     %s"%[i+1,role.capitalize()])
	if not intro:ui.action("Return to assignments",step_job.bind(g,7))
	elif i==0:ui.text("Everyone has a starting job. Read down the gold column. Green cells are assigned. The first line shows what one person adds, then their skill level and weekly pay. Regular pay starts at $12 per week and rises by $4 per level. Idle workers still earn pay. Specialists keep their agreed salary.")
	var crew_names=[]
	var pay=0
	var workers=g.workers(role)
	for worker in workers:
		pay+=Payroll.wage(worker)
		if crew_names.size()<4:crew_names.append(worker.name+" L"+str(worker.level))
	var extra=workers.size()-crew_names.size()
	var roster=", ".join(crew_names)+(" +%d more"%extra if extra else "")
	g.economy.view.line(ui,[roster if roster else "No one assigned","$%d / week"%pay],[3.,1.],"head")
	if role not in ["guard","recruiter","scout"]:
		g.economy.view.line(ui,["%d levels combined"%g.power(role),current_team(g,role)],[1.,1.8],"add")
	ui.text(info[1])
	if g.race.Perks.has(g.s,role):ui.row("Permanent perk",g.race.Perks.EFFECTS[role])
	for crew in [false,true]:
		if crew and role=="scout":
			ui.text("One scout per search. With two scouts both searches run at once. Switching scouts keeps the progress on each search.")
			break
		var shops=crew and role=="salesperson"
		if crew and role in ["guard","recruiter"]:break
		if shops:ui.heading("One clerk   /   Maximum crates sold per week")
		else:ui.heading(("Team   /   "+info[0]) if crew else ("One worker   /   "+info[0]))
		if crew and not shops:
			ui.text("Each step adds one level 5 worker. For example, 10 means two level 5 workers. These are base rates. The green row above shows your active crew.")
		var table=GridContainer.new()
		ui.body.add_child(table)
		table.columns=6
		table.add_theme_constant_override("h_separation",1)
		table.add_theme_constant_override("v_separation",1)
		for start in [1,6]:
			for row in 2:
				for col in 6:
					var n=start+col-1
					var lv=n*5 if crew and not shops else n
					var words="Output" if row else ("Total level" if crew and not shops else "Level")
					if col>0:
						if not row:words=str(lv)
						elif shops:words=str(4+lv)
						elif role=="guard":words="%d%%"%g.race.Perks.guard_accuracy(g.s,lv)
						elif role=="recruiter":words=EstateTime.days(g.race.recruit_hours(lv))
						else:words=effect(role,lv,n if crew else 1)
					var selected=not crew and col>0 and workers.any(func(w):return w.level==lv)
					var l=ui.Paper.label(("✓ " if selected and not row else "")+words,13,ui.CREAM if selected else ui.GREEN,ThemeDB.fallback_font)
					l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
					l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
					l.add_theme_stylebox_override("normal",ui.Paper.sheet(ui.GREEN if selected else (Color("fff8e5") if row else Color("eed89f")),Color.TRANSPARENT,0,4))
					table.add_child(l)
	var next=g.ROLES[i+2].capitalize() if i<6 else "Review assignments"
	ui.primary("Next   →   "+next,step_job.bind(g,i+1))
	var options=[]
	if i>0:options.append(["Back   •   "+g.ROLES[i].capitalize(),step_job.bind(g,i-1)])
	if options:ui.buttons(options)
	return true

# Tutorial progress comes from the estate's own construction queue, so existing
# work, a cancelled placement and a save/reload all lead to the same next step.
const Posts=preload("res://scripts/hq/guard_posts.gd")
const SERVICES={"coop":"food","well":"water","cottage":"beds","church":"happy","tower":"defense"}

func planned(g,kinds,complete=false):
	return g.s.buildings.filter(func(b):return b.kind in kinds and b.hp>0 and (not complete or b.progress>=1.)).size()

func service_met(g,kind,queue):
	var key=SERVICES[kind]
	var have=g.town.defense if key=="defense" else g.s[key]
	var need=g.need() if key=="happy" else g.population()
	if key=="beds":need=maxi(15,need) # Leave room for the first new residents.
	return have+queue.get(key,0)>=need

func service_needed(g):
	var queue=g.town.queued_services()
	for kind in SERVICES:
		# Every guided start teaches the rush order, even if extra guards
		# already cover defense. Respect towers queued in older saves.
		if kind=="tower" and g.build.tutorial_tower() and not planned(g,["tower"]):return kind
		if service_met(g,kind,queue):continue
		if kind=="tower" and planned(g,["tower"]) and not open_watch(g):return "barricade"
		return kind
	return ""

func open_watch(g):
	var guards=g.workers("guard")
	var duty=Posts.assignments(guards,g.s.buildings,true)
	for b in Posts.towers(g.s.buildings):
		if b in duty.values():continue
		for p in guards:
			if not duty.has(int(p.id)):return [p,b]
	return []

func station_guard(g,p,b):
	g.landing.drill.post(p,"tower",b.id)
	g.show_page("Settlement")

func service_units(g,job):
	if job!="barricade":return 1
	return maxi(1,g.population()-g.town.defense-g.town.queued_services().defense)

func service_hint(g):
	var job=service_needed(g)
	if not job:return "Settlement   •   Review the builders’ queue and continue"
	if job=="tower" and open_watch(g):return "Settlement   •   Assign a watchtower lookout"
	if not g.build.can_afford(g.Catalog.ITEMS[job],service_units(g,job)):return "Build → Materials   •   Buy supplies for the "+g.Catalog.ITEMS[job].title
	if job=="tower" and g.build.tutorial_tower():return "Settlement   •   Instant build a watchtower"
	return "Settlement   •   Place a "+g.Catalog.ITEMS[job].title

func open_plan(g,kind):
	g.return_on_foot=false
	if g.third:g.set_third(false)
	if kind=="farm":
		g.center=Vector2(-55,9)
		g.zoom=78.
		g.build.variety="Gros Michel"
	else:
		g.center=Vector2(14,19)
		g.zoom=60.
	g.build.show_buildings("Production" if kind=="farm" else "Village",kind)

func start_service(g,job):
	g.build.choose_overhead(job)
	g.center={"tower":Vector2(0,-12),"barricade":Vector2(0,-12),"church":Vector2(30,12)}.get(job,Vector2(14,12))
	g.zoom=64.

func placed(g,kind):
	var stage=g.s.get("trade_intro","")
	if stage=="shipping" and kind=="farm":
		var total=planned(g,["farm"])
		if total<6:
			g.note("Grove planted   •   Place %d more beside the plantation."%(6-total))
			return true
		g.build.cancel()
		# Keep this purchase separate from later grove additions and damage.
		g.s.first_sale_groves=2*g.build.cash_cost(g.Catalog.ITEMS.farm)
		g.s.trade_intro="contracts"
		g.pause_event("Six groves   •   60 trees","Your six groves now grow 240 crates per full week before bonuses. This matches your packing capacity. Your first warehouse holds 250 crates, just over one full harvest. Check the shipping forecast before signing.",[["Return to Shipping   •   Compare contracts",go.bind(g,"contracts","Shipping")],["Stay here",Callable()]])
		return true
	if stage=="services" and (g.town.SERVICES.has(kind) or kind in ["tower","gatling","auto","mortar","barricade","stone_wall","steel_wall"]):
		g.build.cancel()
		g.show_page("Settlement")
		return true
	return false

func supplied(g,key):
	if g.s.get("trade_intro","")!="services":return
	var job=service_needed(g)
	if job and key in ["stone","wood","metal"] and g.build.can_afford(g.Catalog.ITEMS[job],service_units(g,job)):
		g.note("Materials ready   •   Open Buildings to place the "+g.Catalog.ITEMS[job].title)

func grove_lesson(g,ui,key):
	var blocks=planned(g,["farm"])
	if blocks>=6:
		ui.primary("Return to Shipping   •   Compare contracts",go.bind(g,"contracts","Shipping"))
		return
	ui.text("Place two blocks beside the plantation. Each adds 10 trees and 40 crates a week. The village helps plant these two immediately. That takes your groves from 160 to 240 crates a week before bonuses.")
	ui.row("Grove expansion","%d / 2 placed   •   $%d each"%[maxi(0,blocks-4),g.build.cash_cost(g.Catalog.ITEMS.farm)])
	if not g.build.can_afford(g.Catalog.ITEMS.farm,1):
		ui.primary("Buy missing materials",g.build.show_materials)
	elif key=="Build" and not g.build.materials and g.build.category=="Production":
		ui.text("Choose Banana grove on the left. Click inside each green outline beside the existing trees. The tool stays active for the second block.")
	else:ui.primary("Build more trees   →   Buildings",open_plan.bind(g,"farm"))

func needs_lesson(g,ui,key):
	var job=service_needed(g)
	ui.heading("Resident needs   •   Cover all five services")
	var queue=g.town.queued_services()
	var rows=[]
	for kind in SERVICES:
		var done=service_met(g,kind,{})
		var enough=service_met(g,kind,queue)
		if kind=="tower" and job=="barricade":kind=job
		var item=g.Catalog.ITEMS[kind]
		var status="Met" if done else ("Planned" if enough else "Next" if job==kind else "Later")
		if kind=="tower" and job=="tower" and not planned(g,["tower"]):status="Instant build"
		rows.append([item.title,"+2 defense + guard level" if kind=="tower" else item.benefit,status])
	ui.table(["Suggested building","Adds","Status"],rows)
	if not g.workers("builder"):
		ui.text("There are no active builders. Assign one so construction can start.")
		ui.primary("Review builders",g.show_page.bind("Hiring"))
		return
	if not job:
		if g.town.shortages:
			ui.row("Builders’ queue",g.build.duration(g.build.structure_work()))
			ui.text("Your plan covers all five needs. End the week after the lesson. The numbers in parentheses at the top show how much you’ll have when construction finishes.")
		else:ui.text("All five needs are covered. Watch the totals as the village grows.")
		ui.primary("Next   →   Find a village",go.bind(g,"scout","Villages"))
		return
	if job=="tower":
		var post=open_watch(g)
		if post:
			ui.text("Assign a lookout for two hours’ warning. The tower adds 2 defense. Your guard’s level already counts toward the total, even on patrol.")
			ui.primary("Assign %s to watchtower"%post[0].name,station_guard.bind(g,post[0],post[1]))
			return
	var item=g.Catalog.ITEMS[job]
	var quantity=service_units(g,job)
	ui.text({"coop":"Food is running low. Place a chicken coop to feed the crew.","well":"Now build a second well for drinking water.","cottage":"The starting beds are full. Make room for three new residents before you send scouts out.","church":"Residents need two happiness each. Build a church to lift their spirits.","tower":"Instant build your watchtower by the approach road. Pay 4× the cash and the same materials to finish immediately. Your builders keep working on the queue. On future sites press F in either view to switch construction speed.","barricade":"Drag a line of %d more barricades beside the road. Each adds 1 defense. Leave a gap for the carts."%quantity}[job])
	ui.row(item.title+(" × %d"%quantity if quantity>1 else ""),g.build.price(item,quantity))
	if not g.build.can_afford(item,quantity):
		var costs=[]
		for part in ["wood","stone","metal"]:
			if quantity*item[part]>g.s[part]:costs.append("%d %s short"%[quantity*item[part]-g.s[part],part])
		if costs:
			ui.text("You’re "+", ".join(costs)+". Buy the missing supplies from Captain Hale in Build → Materials. Then return to Buildings.")
		if quantity*g.build.cash_cost(item)>g.s.cash:
			ui.text("Cancel optional construction to recover cash and materials, or sell surplus crates under Build → Materials.")
			ui.primary("Review work queue and refunds",g.show_page.bind("Works"))
		if key!="Build" or not g.build.materials:ui.primary("Buy materials   →   Captain Hale",g.build.show_materials)
	elif job=="tower" and g.build.tutorial_tower():
		ui.primary("Instant build Watchtower   •   $%d"%g.build.cash_cost(item),start_service.bind(g,job))
	elif job=="cottage":
		if key=="Build" and not g.build.materials and g.build.category=="Village":ui.text("Select Cottage, then place it near the existing houses.")
		else:ui.primary("Buildings   →   Cottage",open_plan.bind(g,job))
	else:ui.primary("Place "+item.title,start_service.bind(g,job))

func sale_summary(g,ui):
	var sim=g.economy
	var orders=g.s.get("first_sale_orders",sim.e.signed)
	var cart=g.s.get("first_sale_cart",0)
	var plots=clampi(planned(g,["farm"])-4,0,2)
	var groves=g.s.get("first_sale_groves",plots*g.build.cash_cost(g.Catalog.ITEMS.farm))
	if g.s.has("first_sale_groves"):plots=2
	ui.table(["Capital spending","Paid"],[["%d extra tree blocks"%plots,"$%d"%groves],["Donkey cart","$%d"%cart],["Total investment","$%d"%(groves+cart)]])
	var sold=0
	var expected=0
	var delivered=0
	var received=0
	var deadline=g.now()
	for o in orders:
		sold+=o.n
		delivered+=o.delivered
		received+=o.get("paid_net",0)
		deadline=maxf(deadline,o.due)
	for arrival in sim.itinerary():
		if orders.any(func(o):return o.id==arrival.order):
			expected+=arrival.net
			delivered+=arrival.crates
	var days=1+floori(deadline/24.)-floori(g.now()/24.)
	var forecast=sim.project(days)
	var packed=0
	var added=0
	var used=0
	var spoiled=0
	var shipped=0
	for day in forecast:
		packed+=day.picked
		added+=day.received+day.added
		used+=day.used
		spoiled+=day.rotted
		shipped+=day.sent
	ui.heading("Orders through Week %d"%(1+floori(deadline/24.)))
	ui.table(["First contracts","Forecast"],[
		["Crates sold",sold],
		["Delivered by deadline","%d of %d"%[delivered,sold]],
		["Expected net revenue","$%d after shares"%(expected+received)],
		["Potential harvest","%d crates / week"%floori(sim.insights.crop)],
		["Production capacity","%d crates / week"%floori(sim.insights.rate)],
		["Packed from this week",packed]
	])
	var stock="%d opening + %d packed"%[forecast.front().opening,packed]
	if added:stock+=" + %d received"%added
	if used:stock+=" − %d used"%used
	if spoiled:stock+=" − %d spoiled"%spoiled
	stock+=" − %d shipped"%shipped
	ui.text(stock)
	sim.view.line(ui,["Left at end of Week %d"%(1+floori(deadline/24.)),"%d crates"%forecast.back().close],[2.,1.],"sum")
	ui.text("Potential harvest is a full week of growth. Packed crates depend on staff, time left this week and free warehouse space.")

func go(g,stage,page):
	g.s.trade_intro=stage
	g.ui.scroll.scroll_vertical=0
	g.show_page(page)

func hint(g):
	match g.s.get("trade_intro",""):
		"shipping":return "Shipping   •   Add two blocks of banana trees"
		"contracts":return "Shipping   •   Compare contracts and sign an order"
		"cart":return "Operations   •   Buy a donkey cart to load the ship"
		"cart_bought":return "Operations   •   Review haul and resident needs" if g.town.shortages else "Operations   •   Review your dock route"
		"services":return service_hint(g)
		"scout":
			if not g.workers("scout").any(func(p):return p.get("scout_focus","village")=="village"):return "Hiring   •   Assign a village scout"
			return "M   Villages   •   Review the first survey"
	return ""

func harvest_lesson(sim,ui):
	var r=sim.insights
	var w=[1.1,.9,2.25]
	sim.view.line(ui,["Crates","This week’s rate","What changes it"],w,"head")
	sim.view.line(ui,["Growing","%d/week"%floori(r.crop),"%d connected trees. More trees increase supply."%r.reachable],w)
	sim.view.line(ui,["Picking","%d/week"%floori(r.farm),"Farmers collect fruit. Travel cuts the time they can spend picking."],w,"sub")
	sim.view.line(ui,["Packing","%d/week"%floori(r.pack),"Build another packing house if fruit waits here."],w)
	sim.view.line(ui,["Ready to store","%d/week"%floori(r.rate),"The slowest of these three rates sets the limit."],w,"sum")
	ui.text("Increase the number of trees in your village to meet your packing capacity.")
	sim.view.line(ui,["Storage","%d free"%sim.stockroom(),"Your warehouse holds %d crates. A full warehouse stops picking until a ship sails or you add space."%sim.road.storage],w)


func show_sailings(g):
	var panel=g.ui.sidebar
	if not g.s.econ.offers:return
	panel.jump_to_section("ContractDetails")

func draw(g,ui,key):
	if not g.landing.opening:explain(g,ui,key)
	var stage=g.s.get("trade_intro","")
	if not stage:return
	var sim=g.economy
	var r=sim.insights
	var to={"shipping":"Shipping","contracts":"Shipping","cart":"Logistics","cart_bought":"Logistics","services":"Settlement","scout":"Villages"}[stage]
	if key=="Build" and stage in ["shipping","services"]:to=key
	if key=="Production" and to=="Logistics":to=key
	if key!=to:
		if stage=="scout" and key=="Hiring" and review<0:
			ui.heading("Hiring   •   Send a specialist scout")
			ui.text("Keep one scout searching for villages. Choose a resident who isn’t guarding the village or your only builder, then click their Scout column. The new scout fills the open search automatically. Click a scout’s name to switch between Village and Specialist, then confirm on the left.")
			if g.workers("scout").size()<2 and not g.s.get("scout_shift_used",false):ui.text("You may move one worker to scouting during this lesson even if their one-week shift is still locked.")
			if not ui.sidebar.plan.edits:ui.primary("Return to scout reports",g.show_page.bind("Villages"))
		elif stage!="scout" or key not in ["Build","Hiring"]:
			ui.primary("Continue   •   "+hint(g),g.show_page.bind(to))
		return
	match stage:
		"shipping":
			ui.heading("First sale    1 / 4     •     What can you promise?")
			if g.reading_first_sale:ui.text("Plan freely. Your first week starts when you finish the tutorial and end the turn.")
			if key=="Shipping":harvest_lesson(sim,ui)
			grove_lesson(g,ui,key)
		"contracts":
			ui.heading("First sale    2 / 4     •     Sign an order on the left")
			if g.s.get("retry_sale",false):
				ui.text("The order expired before delivery. Try another buyer."+(" Your cart is still available." if g.s.vehicles else ""))
			ui.text("Start with the buyer’s fruit and quantity. Load the entire order before departure. Your available ships must carry all of it in one sailing. The weekly rows show when the fruit ships and when the money comes back. If you pass, only rivals can bid on that buyer next week. Their declined contracts open for sealed bids. Lowest price wins. You must ship every order you win.")
			ui.table(["On each card","How to read it"],[["Listed","The buyer’s original price and quantity."],["Price and crates","Your actual terms include the seven-week staffing bonus."],["Net revenue","Full payment after shares. Missed deliveries incur a separate penalty."],["Sailing","Forecast departure. You’re paid on return. Yellow needs improvements. Red warns of a block or a conflict."]])
			if not g.s.vehicles:ui.text("You don’t own a cart yet. When a card assumes a cart, its forecast depends on buying one right after signing. Buy it in Operations → Vehicles.")
			if sim.e.offers:
				ui.primary("See sailing dates and signing options",show_sailings.bind(g))
			else:ui.text("New offers arrive next week.")
		"cart":
			ui.heading("First sale    3 / 4     •     Warehouse to dock")
			ui.text("Red lines flag a limit. Read the ledger from the top. Picked crates add to stock. Spoilage and shipments subtract from it. Moving fruit to the dock keeps it in stock until a ship leaves.")
			var route=sim.new_route("small")
			var cart=sim.Routes.RIGS.small
			ui.heading("Your first donkey cart   •   $%d"%sim.equipment_cost(cart[1]))
			ui.table(["Dock route","Now","With a cart"],[["Crates / trip","—",cart[2]],["Crates / week",floori(r.haul),floori(r.haul+route.capacity)],["Crates / 4 weeks",floori(r.haul*4),floori((r.haul+route.capacity)*4)]])
			if route.driver<0:ui.text("Assign a farmer before buying. Each vehicle needs one driver.")
			else:ui.text("One farmer drives automatically. The rates include the trip back. More staffed carts can run together. Roads and better wheels shorten trips. Trucks and rail can collect from partner villages later.")
			ui.primary("Show vehicles on the left   →   Buy a donkey cart there",show_vehicles.bind(g))
		"cart_bought":
			ui.heading("First sale    4 / 4     •     "+("First payment received" if g.s.sales else "First payment pending"))
			ui.table(["Transport","Before","Now"],[["Crates / week",0,floori(r.haul)],["Crates / 4 weeks",0,floori(r.haul*4)]])
			sale_summary(g,ui)
			var raid=g.s.defense
			if g.s.short_since>=0:
				var left=maxf(0.,g.s.short_since+g.town.departure_grace()-g.now())
				sim.view.line(ui,["Settlement   •   Resolve shortages","%s leaves in %.1f wk"%[g.town.next_departure(),left/24.]],[1.4,1.],"warn")
			if raid.get("warned",false):
				sim.view.line(ui,["Defense   •   Prepare for %d troops"%raid["size"],"%.1f h until attack"%maxf(0.,raid.due-g.now())],[1.4,1.],"head")
			ui.primary("Next   →   Check resident needs",go.bind(g,"services","Settlement"))
		"services":
			needs_lesson(g,ui,key)
		"scout":
			ui.heading("Beyond the estate   •   First scout report")
			ui.text("A village scout makes first contact in three weeks. Meet the matriarch, pledge supplies and defend the village. Afterward, speak to her again to offer a share of contract sales in exchange for workers.")
			var searching=g.workers("scout").any(func(p):return p.get("scout_focus","village")=="village")
			if not g.workers("scout").any(func(p):return p.get("scout_focus","village")=="specialist"):
				ui.text("We recommend a second scout to find specialists. In Hiring, select Scout for another resident. Click a scout’s name to switch duties if needed. Confirm with one on Village and one on Specialist.")
				ui.action("Assign a specialist scout",g.show_page.bind("Hiring"))
			else:ui.text("Your specialist scout is searching for skilled recruits. When a lead arrives, you can compete with other companies to hire them.")
			if not searching:ui.action("Assign a village scout",g.show_page.bind("Hiring"))
			else:ui.primary("Scouts dispatched   •   Return to the village",finish.bind(g))

func finish(g):
	g.s.erase("trade_intro")
	g.launch_week.start(g)
	g.close_page()


func show_vehicles(g):
	g.economy.view.expanded="Logistics"
	g.ui.sidebar.jump_to_section("Vehicles")
