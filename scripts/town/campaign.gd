extends Node
## Village requests, public works, tower assignments and the founder's kit.
const VL = preload("res://scripts/world/village_layout.gd")
const RL = preload("res://scripts/world/ranch_layout.gd")
const Works = preload("res://scripts/town/public_works.gd")
const REQUESTS := {"chencho":"Two more trees", "ines":"The chapel roof", "paloma":"Two spare beds", "tomas":"Clean water"}
const JOBS := {"chencho":"grove", "ines":"church", "paloma":"home", "tomas":"pump"}
const PROJECTS := {
	"grove":["Restore the grove",0,0,0,6],
	"church":preload("res://scripts/town/company_rules.gd").CHURCH,
	"home":["Welcome Nico and Nena",0,0,0,4],
	"pump":["Install the pump",4,4,0,10],
	"fruit":["Banana monument",3,1,8,4],
	"founder":["Founder statue",3,3,16,5],
	"pool":["Swimming pool",6,4,30,9],
	"hospital":["Hospital",12,6,48,15]}
var main: Node
var world: Node3D
var town: RefCounted
var player: Node3D
var works: Node3D
var c: Dictionary:
	get: return town.civic
var parts_at := RL.bridge_foot() - RL.CENTER + Vector2(4,-13)
var community:=preload("res://scripts/town/community.gd").new()
var bay = preload("res://scripts/town/bahia.gd").new()
var quests: Node3D

var turrets: Node                # peel_turrets.gd

func setup(game: Node) -> void:
	main = game
	world = main.town_world
	town = world.town
	player = main.survivor
	works = Works.new()
	world.add_child(works)
	works.setup(self)
	quests = preload("res://scripts/town/quests.gd").new()
	world.add_child(quests)
	quests.setup(self)
	add_child(community)
	community.setup(self)
	turrets = preload("res://scripts/town/peel_turrets.gd").new()
	add_child(turrets)
	turrets.setup(self)
	main.add_child(bay)
	bay.setup(self)
	main.build_grid.shelter_changed.connect(sync_grid)
	var labels := preload("res://scripts/town/field_labels.gd").new()
	add_child(labels)
	labels.setup(self)
	restore()
	var tutorial:=preload("res://scripts/town/first_steps.gd").new()
	add_child(tutorial)
	tutorial.setup(self)

func restore() -> void:
	bay.restore()
	if quests.heard("chencho") and not quests.done("chencho"): c.restore_grove=true
	quests.refresh()
	if main.day.first_due == -2.0 and not world.raid.active and not main.story.has("raid_1"):
		main.story.beats["raid_1"] = true
	if main.standalone:
		c.accepted = town.plot_owned
	elif main.day.first_due == -2.0 or main.day.raided:
		c.accepted = true
	if main.day.raided and not world.raid.active and not main.story.has("raid_1"):
		main.story.beats["raid_1"] = true
	if main.day.first_due == -1 and town.crafted.has("38_revolver") and not main.day.raided:
		c.accepted = true
		main.day.first_due = main.day.clock.minute + 60 - main.day.FIRST_WALK
	sync_grid()
	works.refresh()
	dress()

const Road = preload("res://scripts/world/north_road.gd")
func capital_beds() -> Array:
	return main.build_grid.homes.filter(func(at): return Rect2(VL.LOT-Vector2(5,5),Vector2(10,10)).has_point(Vector2(at.x,at.z)-RL.CENTER))

func sync_grid() -> void:
	community.scan()
	town.towers.clear()
	town.cover_sites.clear()
	for piece in main.build_grid.edges.values():
		if Road.north(piece.global_position) or (piece.track_damage and not piece.efficiency()): continue
		if piece.def.base_id == "barricade" and piece.key.z == 0:
			var at: Vector3 = piece.global_position
			town.cover_sites.append(Vector2(at.x,at.z)-RL.CENTER+(Vector2(0,1) if piece.key.w == 0 else Vector2(1,0)))
	var has_pump := false
	for piece in main.build_grid.furniture.values():
		if Road.north(piece.global_position) or (piece.track_damage and not piece.efficiency()): continue
		if piece.def.shape == "pump": has_pump = true
		if piece.def.base_id != "guard_tower" or not piece.player_built: continue
		var at: Vector3 = piece.global_position
		var pos := Vector2(at.x,at.z) - RL.CENTER
		var key := hash(str(piece.key))
		var ladder: Vector3 = piece.get_node("Ladder").global_position
		town.towers[key] = {"pos":pos, "ladder":Vector2(ladder.x,ladder.z)-RL.CENTER, "deck":at.y + 3.13,"tree":pos + Vector2(2.1,0)}
	for p in town.with_job("guard"):
		if p.post != -1 and not town.towers.has(int(p.post)):
			town.assign(p.id,"guard")
	if c.projects.has("home"):
		settle()
		community.allocate()
	works.trees()

func settle() -> void:
	var beds: Array = capital_beds()
	for i in 2:
		var p: Dictionary = town.person(["nico","nena"][i])
		if p.arrives>=999999: continue
		p.arrives = mini(town.day,p.arrives)
		if i < beds.size():
			p.home = Vector2(beds[i].x,beds[i].z) - RL.CENTER
			p.spot = p.home
		else:
			p.spot = VL.PLAZA + Vector2(3+i,5)
			p.home = p.spot

func posts(p: Dictionary) -> Dictionary:
	var buttons := []
	for where in town.WATCHES:
		buttons.append({"text":town.WATCHES[where],"on":p.post==-1 and p.get("watch","road")==where,"do":town.watch.bind(String(p.id),where),"tip":"Warns you when soldiers come this way. Every guard runs to the side under attack."})
	var keys: Array = town.towers.keys()
	keys.sort()
	# One button each for towers and turrets, so a long fort fits on the crew card.
	var n := keys.find(p.post)
	buttons.append({"text":"No towers built" if keys.is_empty() else ("Tower %d" % (n+1) if n >= 0 else "Guard tower"),"width":150.0,"off":keys.is_empty(),"on":n>=0,"do":post_menu.bind(String(p.id))})
	var guns: Array = town.stations.keys()
	var mine := guns.find(p.get("station",""))
	buttons.append({"text":"No turrets built" if guns.is_empty() else ("Turret %d" % (mine+1) if mine >= 0 else "Peel turret"),"width":150.0,"off":guns.is_empty(),"on":mine>=0,"do":post_menu.bind(String(p.id))})
	return {"row":"Guard post", "buttons":buttons}

## Every tower and turret, with who's already there.
func post_menu(id: String) -> void:
	main.story.card.open(func():
		var items := []
		var who: Dictionary = town.person(id)
		var keys: Array = town.towers.keys()
		keys.sort()
		for k in keys:
			var info: Dictionary = town.towers[k]
			var holder: Array = town.people.filter(func(p): return p.id != id and p.post == k)
			items.append({"text":"%sTower %d  •  %d east, %d north" % ["✓ " if who.post == k else "",keys.find(k)+1,info.pos.x,-info.pos.y],
				"note":"Guard tower","off":"%s is up there" % holder[0].name if not holder.is_empty() else "","do":post_guard.bind(id,k)})
		var guns: Array = town.stations.keys()
		for k in guns:
			var at: Vector2 = town.stations[k]
			var holder: Array = town.people.filter(func(p): return p.id != id and p.get("station","") == k)
			items.append({"text":"%sTurret %d  •  %d east, %d north" % ["✓ " if who.get("station","") == k else "",guns.find(k)+1,at.x,-at.y],
				"note":"Peel turret" + ("  •  %s moves off it" % holder[0].name if not holder.is_empty() else ""),"do":town.man_turret.bind(id,k)})
		return {"title":"Where should %s stand guard?" % who.name,"items":items,"close":"Done"})

func post_guard(id: String, key: int) -> void:
	town.assign(id,"guard",key)

func fruit_left(key: int) -> float:
	return maxf(0.0, float(c.fruit.get(str(key),0)) - (town.day * 1440.0 + town.minute))

## Guard towers no longer come with a banana tree.
func fruit(_key: int) -> int:
	return 0

func pick_tree(key: int, by_player := false) -> int:
	if not town.towers.has(key) or fruit(key) == 0: return 0
	c.fruit[str(key)] = town.day * 1440.0 + town.minute + town.grow_minutes()
	if by_player: player.add_ammo("bananas",10)
	works.trees()
	return 10

func eat() -> void:
	if player.health.health >= player.health.max_health:
		main.hud.toast("Already at full health")
		return
	if int(player.ammo.get("bananas",0)) > 0:
		player.add_ammo("bananas",-1)
	elif player.mag > 0 and player.weapon.get("ammo","") == "bananas":
		player.mag -= 1
	else:
		main.hud.toast("No bananas left. Open a storehouse crate.")
		return
	player.health.heal(10)
	player._push_hud()
	main.hud.toast("Banana break  •  %d / 100 health" % player.health.health)

## The request a villager has for you when you talk to them ("" if none right now).
func request_for(id: String) -> String:
	return String(quests.TITLES[id]) if quests.current() == id else ""

func follow(id: String) -> void:
	quests.talk(id)

func current() -> String:
	return quests.current()

const Paper=preload("res://scripts/ui/paper.gd")
const Icon=preload("res://scripts/ui/settlement_bar.gd").Icon
var section:="Ledger"

func band(items:Array,title:String,icon:String="Crates",alert:=false) -> void:
	items.append({"custom":strip.bind(title,icon,alert),"band":title,"icon":icon,"alert":alert})

func strip(_act:Callable,title:String,icon:String,alert:bool) -> Control:
	var ui=main.story.crew_book
	var root:VBoxContainer=ui.column(0)
	var row:HBoxContainer=ui.line(ui.panel(root,Color("923b2b") if alert else Color("174840"),9),12)
	var mark:=Icon.new()
	mark.kind=icon
	mark.color=Color("ffce65")
	row.add_child(mark)
	var label:Label=ui.label(row,title,17,Color("fff9e5"),true,true)
	label.add_theme_font_override("font",Paper.stencil())
	return root

func table(items:Array,headers:Array,rows:Array) -> void:
	items.append({"custom":matrix.bind(headers,rows),"headers":headers,"rows":rows})

func matrix(_act:Callable,headers:Array,rows:Array) -> Control:
	var ui=main.story.crew_book
	var root:VBoxContainer=ui.column(2)
	for index in range(-1,rows.size()):
		var data:Array=headers if index==-1 else rows[index]
		var row:HBoxContainer=ui.line(ui.panel(root,Color("decfa9") if index==-1 else (Color("fffbee") if index%2==0 else Color("efe6cf")),7),10)
		if headers[0]=="Service":
			var mark:=Icon.new()
			mark.kind={"Citizens":"Crew","Beds":"Shelter","Food":"Plants"}.get(data[0],data[0])
			mark.color=ui.GREEN
			row.add_child(mark)
		for j in data.size():
			var color:Color=Paper.INK
			if index<0: color=Paper.PENCIL
			elif j==1: color=ui.GREEN
			if headers[0]=="Service" and index>=0 and int(data[1])<int(data[2]): color=ui.RED
			var cell:Label=ui.label(row,str(data[j]),15 if index<0 else 17,color,j<2,true)
			cell.size_flags_stretch_ratio=2.8 if j==data.size()-1 else 1.15
			cell.add_theme_font_override("font",Paper.stencil() if index<0 else Paper.money() if j==1 else Paper.typed())
	return root

func resume_map(speed:=1) -> void:
	main.story.card.close()
	main.management.set_speed(speed)

func map_action(id:String) -> void:
	main.story.card.close()
	var m=main.management
	if not m.active: m.enter()
	if main.standalone and main.estate.planning() and town.plot_owned:
		if id=="map":
			if m.overhead: return
			m.leave(true)
			m.enter(true)
		elif id=="field": m.field.open("Production")
		else: m.field.place(id)
		return
	if id=="map": return
	if id=="field":
		m.focus_at(VL.at(VL.SMALL_FIELD.get_center()))
		m.inspect("Field")
		return
	var tab=m.panel   # the Settlement tab stays open beside the map while you place things
	if not (tab.visible and (tab.page=="Settlement" or (main.standalone and tab.page=="Build"))): tab.open("Settlement")
	m.set_build(true,true)
	m.build.material=0
	m.build.pieces=m.build.Catalog.pieces()
	m.build.select(m.build.pieces.find(m.build.Catalog.get_def(id)))
	m.desk.choose(0)

func build_options(items:Array,group:String,ids:Array) -> void:
	var buttons:=[]
	for id in ids:
		var d:Dictionary=main.build_mode.Catalog.get_def(id)
		var rank_needed:int=d.get("rank",0)
		var locked:bool=community.rank("Builder")<rank_needed
		buttons.append({"text":d.name+("  •  Lv %d"%rank_needed if locked else ""),"tip":d.get("benefit","")+"   /   "+Inventory.format_cost(d.cost),"off":locked or not town.plot_owned,"width":135.,"do":map_action.bind(id)})
	items.append({"row":group,"buttons":buttons})

func settlement(items:Array) -> void:
	items.append_array(settlement_rows())

## Settlement: the stats of every village you control, each with a Build button by its name.
## Building happens on the map (B or the button), not in this page.
func settlement_rows(view:="Settlement") -> Array:
	var items:Array=[]
	var co=main.company
	if view in ["Defense","Happiness"]:
		items.append({"custom":settlement_board.bind(view)})
		if view=="Defense":
			items.append({"band":"Next raid   /   "+main.day.countdown()})
			items.append({"text":"Guard assignments","do":open_tab.bind("Hiring")})
			if not co.front.state.held.is_empty(): items.append({"text":"Missing residents • "+str(co.front.state.held.size()),"do":main.estate.open_desk.bind("Watch") if main.standalone else co.ui.show.bind(co.front.board)})
		else:
			items.append({"text":"Dividends","do":show_hall})
			community.request_rows(items)
		return items
	var needs:Array=community.shortages()
	var payroll=preload("res://scripts/town/payroll.gd")
	items.append({"row":payroll.status(town),"buttons":[{"text":"Pay arrears","off":town.money<=0 or town.owed==0,"do":payroll.repay.bind(town)}]})
	if community.has_method("request_rows"): community.request_rows(items)
	var warning:bool=not needs.is_empty() and community.watching()
	var left:=float(c.get("leave_by",community.now()+1440.*community.grace_days()))-community.now()
	items.append({"village":"Puerto Platanera","note":"Capital   •   %d residents"%town.present().size(),"build":build_village.bind(false),"alert":warning})
	if warning: items.append({"say":"Fix "+", ".join(needs)+(" before End Day" if main.standalone else " within "+Paper.span(maxf(0,left)))+" or one resident leaves.","color":Paper.LABEL_RED})
	items.append({"custom":settlement_board})
	items.append({"row":"Village services","buttons":[{"text":"Dividends","do":show_hall},{"text":"Wardrobe","do":wardrobe}]})
	var cd:String=main.estate.forecast() if main.standalone else main.day.countdown()
	items.append({"text":"Guard assignments","do":open_tab.bind("Hiring")})
	items.append({"band":"Home defense"+("   /   "+cd if cd!="" else "   /   Next attack follows the first export payment")})
	if not co.front.state.held.is_empty(): items.append({"text":"Missing residents • "+str(co.front.state.held.size()),"do":main.estate.open_desk.bind("Watch") if main.standalone else co.ui.show.bind(co.front.board)})
	town.Shops.rows(town,items)
	var league=co.competition
	if league.active:
		items.append({"text":"Revolution progress","do":main.management.panel.open.bind("Revolution")})
		for k in league.s.villages.size():
			var v:Dictionary=league.s.villages[k]
			if v.owner!=0: continue
			items.append({"village":v.name,"note":"Partner • +1 slot, %d%% share"%(v.get("rate",0) if v.get("rate",0) else town.trade.partner_percent()),"build":main.estate.open_desk.bind("Partners") if main.standalone else league.ui.show.bind("Council",k),"button":"View"})
			if v.has("picks"): items.append({"say":"People here are ready to move to your town. View to choose who comes.","color":Paper.LABEL_GREEN})
			if v.get("trouble","")!="": items.append({"say":v.trouble+" • Respond by Day "+str(v.since+3),"color":Paper.LABEL_RED})
	return items

## Citizens as faces, then each need with what you have and what you could build (settlement_board.gd).
func settlement_board(act:Callable,view:="") -> Control:
	var board=preload("res://scripts/ui/settlement_board.gd").new()
	board.filter_key=view
	board.g=self
	board.act=act
	return board

## Build button: the overhead map over that village, in build mode.
func build_village(north:bool) -> void:
	main.story.card.close()
	var m=main.management
	if not m.active: m.enter()
	m.focus_at(main.company.scene.loc(Vector2.ZERO) if north else VL.at(VL.PLAZA))
	m.set_build(true)

func set_food(n:int) -> void:
	c.ration=n

func skills(items:Array) -> void:
	band(items,"%s   /   %s"%[c.name,community.badge_text()],"Crew")
	items.append({"custom":skill_tree})

func skill_tree(_act:Callable) -> Control:
	var v:Control=preload("res://scripts/ui/skill_tree.gd").new()
	v.community=community
	v.on_pick=func(key:String): community.improve(key)
	v.close=main.story.card.close
	return v

## The Lab tab: the banana variety tree (once the rival companies have arrived).
func lab_rows() -> Array:
	var items:Array=[]
	var league=main.company.competition
	if not league.active:
		items.append({"say":"The lab opens in Chapter 2, when the rival companies arrive. Hire a Botanist to start research."})
		return items
	if not town.facility("research_bench") and not c.get("legacy_lab",false):
		items.append({"row":"Research paused • build a bench, then staff Botany","buttons":[main.management.panel.Production.build(self,"research_bench")]})
	if main.standalone:
		items.append(main.estate.funding_row())
		items.append_array(main.estate.workshop.projects())
	league.ui.lab(items)
	return items

## Redraws whichever journal is showing (on foot or over the map).
func refresh_journal() -> void:
	if main.story.card.is_open: main.story.card.refresh()
	elif main.management.panel.visible: main.management.panel.refresh()

func switch_tab(next:String) -> void:
	section=next
	if next=="Shipping" and current()=="" and main.story.has("raid_1") and not c.get("briefed",false):
		economy()
	if next=="Hiring": main.story.crew_book.prepare(main.story)

func journal_map() -> void:
	if not main.management.active: main.management.enter()
	if main.management.active:
		main.management.panel.open("Ledger")
		main.management.desk.refresh()   # the notice moves over to the map side

## Opens the journal on one tab: over the map if the overhead view is up, on foot otherwise.
## Fast travel: every settlement you hold, and every village you've won over.
func travel_spots() -> Array:
	if main.standalone: return []
	var co=main.company
	var spots:Array=[]
	for site in co.front.sites.values():
		if co.front.owned(site.id):
			var off:=Vector2(-3,2) if site.id=="ridge" else Vector2(2.5,-4)
			spots.append([site.title,co.world._on_ground(site.plaza+off)])
	if co.competition.active:
		for k in co.competition.s.villages.size():
			var v:Dictionary=co.competition.s.villages[k]
			if v.owner==0: spots.append([v.name,co.scene.point(co.competition.place(3+k)+Vector2(0,3))])
	return spots

func travel_problem() -> String:
	if player.dead: return "You're knocked out."
	if main.management.active: return "Leave the overhead view first."
	if world.carried>0: return "Put the crate down first."
	if world.raid.active and (player.global_position-world._on_ground(VL.PLAZA)).length()<120.: return "Not in the middle of a fight."
	return ""

func fast_travel(title:String) -> bool:
	var why:=travel_problem()
	if why!="":
		main.hud.toast(why)
		return false
	for spot in travel_spots():
		if spot[0]!=title: continue
		if main.company.riding: main.company.mount(false)
		main.story.card.close()
		main.day.stop_waiting()
		player.global_position=spot[1]+Vector3.UP*0.2
		player.velocity=Vector3.ZERO
		main.hud.toast("Arrived at "+title)
		return true
	return false

## The travel list as card rows (the M map and the chapter-one travel card use it).
func travel_rows(items:Array) -> void:
	var buttons:Array=[]
	for spot in travel_spots(): buttons.append({"text":spot[0],"do":fast_travel.bind(spot[0]),"off":travel_problem()!=""})
	items.append({"line":"Fast travel","value":"Y goes straight home"})
	items.append({"row":"","buttons":buttons})

func open_tab(title:String) -> void:
	if main.standalone and title=="Skills":
		main.story.card.open(community.level_card)
		return
	if main.standalone and not main.management.active:
		# A dock or hiring interaction should use the same journal as L.
		main.story.card.close()
		main.management.enter()
		if main.management.active: main.management.set_speed(0)
	if main.management.active:
		main.story.card.close()
		main.management.panel.open(title)
		return
	main.day.stop_waiting()
	switch_tab(title)
	main.story.card.open(book)

func open_book() -> void:
	if main.standalone:
		open_tab("Ledger")
		return
	if main.management.active:
		main.story.card.close()
		journal_map()
		return
	section="Ledger"
	main.day.stop_waiting()
	main.story.card.open(book)

func book() -> Dictionary:
	if section=="Skills": return community.level_card()
	var items:Array=[]
	var tabs:=[]
	var panel=main.management.panel
	var current_group=panel.group_of(section)
	for group in panel.groups:
		var first=panel.groups[group][0]
		tabs.append({"text":group,"on":group==current_group,"do":open_tab.bind(first) if main.standalone else switch_tab.bind(first)})
	items.append({"row":"","buttons":tabs})
	tabs=[]
	for title in panel.groups[current_group]+["Skills"]:
		var caption=panel.CAPTIONS.get(title,title)
		if main.standalone: caption=panel.estate_journal.TITLES.get(title,caption)
		tabs.append({"text":caption,"on":section==title,"do":open_tab.bind(title) if main.standalone else switch_tab.bind(title)})
	tabs.append({"text":"Map","do":map_action.bind("map"),"tip":"Inspect buildings • B builds • Space toggles pause • Tab returns to your character"})
	items.append({"row":"","buttons":tabs})
	match section:
		"Fleet": items.append({"custom":panel.embed.bind(panel.fleet_page(self,town))})
		"Defense","Happiness": items.append({"custom":panel.embed.bind(settlement_rows(section))})
		"Specialists": items.append({"custom":panel.embed.bind(panel.specialist_rows(town))})
		"Hiring":
			var rows:Array=[]
			panel.roster(rows,town)
			items.append({"custom":panel.embed.bind(rows)})
		"Trade": items.append({"custom":panel.embed.bind(panel.TradeMeeting.rows(panel))})
		"Office": items.append({"custom":panel.embed.bind(panel.CharterOffice.rows(panel))})
		"Sealed bids": items.append({"custom":panel.embed.bind(panel.AuctionBook.rows(panel))})
		"Markets": items.append({"custom":panel.embed.bind(panel.market_rows(town))})
		"Logistics": items.append({"custom":panel.embed.bind(panel.Production.logistics(self,town))})
		"Production": items.append({"custom":panel.embed.bind(panel.Production.overview(self,town))})
		"Manifest": items.append({"custom":panel.embed.bind(panel.SupplyBook.manifest(town) if town.trade.charter() else panel.Production.manifest(town,panel.Production.forecast(town)))})
		"Ledger":
			items.append({"custom":panel.embed.bind([panel.ledger(town)]+panel.SupplyBook.forecast(panel) if town.trade.charter() else [panel.ledger(town),panel.yield_plan(town,town.trade.capacity_plan())])})
			requests(items)
		"Shipping":
			if town.civic.get("shipping",false):
				items.append({"custom":panel.embed.bind(panel.dashboard(self,town))})
			else: shipping(items)
		"Settlement": items.append({"custom":panel.embed.bind(settlement_rows())})
		"Skills": skills(items)
		"Lab": items.append({"custom":panel.embed.bind(lab_rows())})
		"Tasks in progress","Missions","Competition","Revolution": items.append({"custom":panel.embed.bind(panel.extra_page(section))})
	return {"title":"Business journal","who":"%s    /    %s"%[c.company,section],"corner":"Day %d   •   $%d"%[town.day,town.money],"width":minf(990.,main.get_viewport().get_visible_rect().size.x-128.),"items":items,"close":"View map   •   Space toggles pause   /   Tab returns to town" if main.management.active else "Back to town"}

func figures(act:Callable) -> Control:
	var ui=main.story.crew_book
	var box:VBoxContainer=ui.column(6)
	var strip:HBoxContainer=ui.line(box,4)
	var due:int=town.wages_due()+main.company.competition.due()
	if main.company.s.signed: due+=main.company.payroll_due()
	ui.metric(strip,"Cash on hand","$%d"%town.money)
	ui.metric(strip,"Sales today","$%d"%town.summary().sales)
	ui.metric(strip,"Payroll due","$%d"%due)
	ui.metric(strip,"After payroll","$%d"%(town.money-due),ui.RED if due>town.money else ui.GREEN)
	ui.metric(strip,"Next 24 h","≤ %d crates"%town.forecast())
	strip.tooltip_text="Forecast assumes prompt harvesting. One crate every six hours per tree. Each active farmer level cuts ten minutes, down to two hours. Payroll includes signed specialists."
	return box

## The village requests (chapter 1) under the Ledger, so the journal still says what to do next.
func requests(items:Array) -> void:
	if main.story.has("raid_1") and quests.current()=="":
		band(items,"Chapter 2    /    "+("First export" if not graduated() else "Expansion"),"Money")
		items.append({"row":"Chapter 2   •   "+("First export" if not c.get("briefed",false) else "Shipping ledger"),"buttons":[{"text":"Open Shipping","width":180.,"on":true,"do":economy}]})
		items.append({"say":lesson(),"size":15})
		return
	band(items,"Village requests","Crew")
	if not main.story.has("raid_1"):
		if not c.accepted: items.append({"say":"Talk to Remedios in the plaza. Accepting starts the soldiers' march."})
		else:
			items.append({"line":"Workbench   •   Old house","value":"Ready" if town.crafted.has("38_revolver") else "Use Remedios’s kit"})
			items.append({"row":"Road defense   •   %d / 2 guards"%town.with_job("guard").size(),"buttons":[{"text":"Review guards","width":130.,"do":switch_tab.bind("Hiring")}]})
		return
	if bay.busy():
		items.append({"say":bay.step()[2]})
		return
	var now: String = quests.current()
	items.append({"say":"%s  •  %s" % ["Fishing crew" if now=="alcazar" and c.has("bay") else quests.GIVERS[now], quests.TITLES[now]]})
	if not quests.heard(now): items.append({"say":quests.nudge(now)})
	else:
		items.append_array(quests.steps(now))
		if now == "chencho": items.append_array(main.story._sucker_items())
		items.append({"text":"Read the request again","do":quests.talk.bind(now)})

func overview(items:Array) -> void:
	var books:Dictionary=town.summary()
	if main.story.has("raid_1") and quests.current()=="":
		var wages:int=town.daily_wages()
		var daily:int=4*town.trade.spot_price()-wages
		band(items,"Chapter 2    /    "+("First export" if not graduated() else "Expansion"),"Money")
		table(items,["Income","Wages","Net / day","At the local galley"],[["$%d max"%(4*town.trade.spot_price()),"$%d"%wages,Paper.dollars(daily),"Four sales per day. Exports pay on arrival."]])
		items.append({"row":"Chapter 2   •   "+("First export" if not c.get("briefed",false) else "Shipping ledger"),"buttons":[{"text":"Open Shipping","width":180.,"on":true,"do":economy}]})
		items.append({"say":lesson(),"size":17})
		if daily<0:
			items.append({"say":"Even with four galley sales, wages cost $%d more each day. Cash covers %d days at that rate."%[-daily,maxi(0,town.money)/(-daily)],"size":16,"color":Paper.LABEL_RED})
	else: band(items,"Village requests    /    Chapter 1","Crew")
	if not main.story.has("raid_1"):
		items.append({"say":"Doña Remedios • Keep the harvest"})
		if not c.accepted:
			items.append({"say":"Talk to Remedios in the plaza. Accepting starts the 60-second countdown."})
		else:
			items.append({"line":"Workbench   •   Old house","value":"Ready" if town.crafted.has("38_revolver") else "Use Remedios’s kit"})
			items.append({"row":"Road defense   •   %d / 2 guards"%town.with_job("guard").size(),"buttons":[{"text":"Review guards","width":130.,"do":switch_tab.bind("Hiring"),"tip":"Assign Lupe and Beto to Guard. Each draws one collector away from you."}]})
			items.append({"say":"X takes cover at the farm boulder. H eats a banana for 10 health.","size":16})
	else:
		items.append({"say":"✓  The collectors have gone. Watch for the next bugle."})
		var now: String = quests.current()
		var left := 0
		for id in quests.ORDER:
			if not quests.done(id): left += 1
		if bay.busy():
			items.append({"say":bay.step()[2]})
		elif now != "":
			items.append({"say":"%s  •  %s" % ["Fishing crew" if now=="alcazar" and c.has("bay") else quests.GIVERS[now], quests.TITLES[now]]})
			if not quests.heard(now):
				items.append({"say":quests.nudge(now)})
			else:
				items.append_array(quests.steps(now))
				if now == "chencho" and quests.planted()<2: items.append({"say":"Chencho and Tomás can plant the two remaining sites while assigned as farmers."})
				items.append({"text":"Read %s’s request again" % String(quests.GIVERS[now]).get_slice(" ",0) if now!="alcazar" else "Read the housing request again","do":quests.talk.bind(now)})
		if now != "":
			items.append({"text":"How to earn money","tip":"Check the next sale, contract prices and daily wages.","do":func(): main.story.crew_book.open(main.story,"Sales & profit")})
	band(items,"Operations    /    Day %d"%town.day,"Plants")
	table(items,["Team","Working","On hand","Output"],[
		["Farmers",town.with_job("farmer").size(),"%d trees"%town.plants().size(),"%d crates at maturity per day"%(town.plants().size()*6)],
		["Sales",town.with_job("shipper").size(),"%d at pier"%town.count("ship"),"%d at sea   •   %d stored"%[town.count("sea"),town.count("store")]],
		["Guards",town.with_job("guard").size(),"%d towers"%town.towers.size(),"Raid active" if world.raid.active else "On patrol"]])
	band(items,"Today’s cash flow","Money")
	table(items,["Income","Spending","Change","Includes"],[["$%d"%books.earned,"$%d"%(books.running+books.invested),Paper.dollars(books.net),"Sales, finds, purchases and wages"]])
	if c.has("leave_by") and not community.shortages().is_empty():
		items.insert(2,{"text":"Shortage   •   "+", ".join(community.shortages())+"   •   "+Paper.span(maxf(0,c.leave_by-community.now()))+" to prevent departure","do":switch_tab.bind("Settlement")})

func sheet(title: String,items: Array) -> Dictionary:
	return {"title":title,"who":"%s   /   %s" % [c.company,c.name],"corner":"$%d  •  %d happy" % [town.money,town.happiness()],"width":780.0,"items":items,"close":"Return"}

func guide() -> void:
	if main.standalone:
		main.story.card.open(func():return sheet("Village Defense",[
			{"say":"Red dots mark open decisions. Press T to jump to the next one and L for the ledger. Choose End Day when ready."},
			{"say":"Build a warehouse with B, then buy a donkey cart and sign an order in Commerce. Each farmer level shortens the six-hour tree cycle by ten minutes, even while driving."},
			{"say":"Assign scouts in Settlement → Hiring. Press M to choose what each scout searches for. Select Visit from the report or Republic → Villages to help a council. The first specialist takes one day and the first village takes two. Later searches take 10 days minus half a day per level."},
			{"say":"Check Settlement → Defense before ending the day. The economy runs, then you defend the flag in third person. After the raid the books close and a new turn begins."},
			{"say":"Tab switches views. F5 saves, F9 loads and F8 restores the morning checkpoint."},
			{"text":"Business journal","do":open_book}]))
		return
	main.story.card.open(func(): return sheet("Field guide",[
		{"say":"Tab opens the live map. L toggles the journal. Space pauses or resumes. Press 0 for half speed. Walk into the clouds on foot to chart new land. T speeds time toward the next event."},
		{"say":"Trees produce a crate every six hours. Each active farmer level cuts ten minutes, down to two hours. White timers show hours and minutes left. Green checks mean ripe. Farmers bring crates to your warehouse. A vehicle and driver are required to reach the dock."},
		{"say":"Hold E by a vacant mound with a crate, reserve one in L, or store it in a warehouse for export. A farmer plants reserved crates automatically. Saplings follow the same timer. Level 3 farmers can cross two crates to grow Sun Gold."},
		{"say":"L → Hiring hires farmers, who harvest fruit or drive a dock route. Salespeople raise prices. A larger office opens new ports. Pay the first day on hire, then $4 plus $2 per job level at 11:59 pm. L → Shipping shows what will sell."},
		{"say":"B builds on foot or overhead. ← → select, ↑ ↓ or wheel change rows, M changes material. Buy supplies from Hale. A Village Cottage houses three people. Z at the plaza or a bed lets you sleep. F5 saves the town, F9 reloads."},
		{"text":"Business journal","do":open_book}]))

func project_item(key: String) -> Dictionary:
	var row: Array = PROJECTS[key]
	var cost := {"wood":row[1],"scrap_metal":row[2]}
	var off := ""
	if c.projects.has(key): off = "Complete"
	elif not main.story.has("raid_1"): off = "Defend the village first"
	elif key == "home" and capital_beds().size() < 2: off = "Needs two beds in finished rooms"
	elif key == "pump" and not c.seal: off = "Find the brass seal"
	elif not Inventory.can_afford(cost): off = "Missing " + Inventory.format_cost(Inventory.missing(cost))
	elif town.money < row[3]: off = "Short of funds"
	var terms := "%d wood, %d metal, $%d   •   " % [row[1],row[2],row[3]] if row[1] > 0 else ""
	return {"text":row[0]+"   +%d happiness" % row[4],"note":terms+("Unlocks a teal suit" if key=="grove" else "Permanent benefit"),"off":off,"do":complete.bind(key)}

func complete(key: String) -> void:
	if key in ["pump","grove"] or project_item(key).off != "": return
	var row: Array = PROJECTS[key]
	if not town.wage_ok(row[3],"project "+key): return
	if not Inventory.spend({"wood":row[1],"scrap_metal":row[2]}): return
	if row[3] > 0: town.book(-row[3],"civic",row[0])
	c.projects[key] = row[4]
	if key=="church":
		c.repair_until=town.day*1440.+town.minute+480.
		var worker:Dictionary=town.person(c.get("builder","ines"))
		if not worker.is_empty():
			town._drop_all(worker)
			worker.task={}
	if key == "home":
		settle()
		for uid in ["nico","nena"]:
			var person:Dictionary=town.person(uid)
			person.pos=VL.FAMILY+Vector2.RIGHT*(1 if uid=="nico" else -1)
			person.task={}
		world.sync()
	works.refresh()
	world.nav.rescan()
	main.hud.toast(row[0]+"  •  Complete")

func show_hall(money_only:=false) -> void:
	main.story.card.open(func():
		var n: int = town.present().size()
		var items := [{"say":"%d citizens   •   %d happiness needed for %d residents   •   $%d wages due" % [n,town.threshold(n+1),n+1,town.wages_due()]},
			{"say":"Base 35. Unpaid wages cost 20 happiness. A dividend pays every citizen $2 and adds 12 happiness through the following day. Wages come first."},
			{"text":"Pay $%d once" % town.dividend_cost(),"off":"Buy the field first" if not town.plot_owned else "Already paid today" if c.bonus_until > town.day else ("Keep enough for wages" if town.money < town.dividend_cost()+town.wages_due() else ""),"do":town.dividend},
			{"text":"Daily dividend   •   "+("ON" if c.daily else "OFF"),"note":"Pay after wages when affordable.","do":func(): c.daily = not c.daily}]
		if not money_only:
			for k in ["church","fruit","founder","pool","hospital"]: items.append(project_item(k))
		items.append({"text":"Business journal","do":open_book})
		return sheet("Happiness   /   %d of 100" % town.happiness(),items))

func wardrobe() -> void:
	main.story.card.open(func(): return sheet("Company wardrobe",[
		{"text":"Golden hat   •   "+("On" if c.hat else "Off"),"off":"" if main.story.has("raid_1") else "Defend the village","do":toggle.bind("hat")},
		{"text":"Teal suit   •   "+("On" if c.suit else "Off"),"off":"" if c.projects.has("grove") else "Restore the grove","do":toggle.bind("suit")},
		{"say":"Valuables   •   %d watches   /   %d necklaces   •   Sell to Captain Hale"%[c.watch,c.get("necklace",0)]},
		{"text":"Business journal","do":open_book}]))

func toggle(key: String) -> void:
	c[key] = not c[key]
	dress()

func dress() -> void:
	if player.rig:
		player.rig.fabric.set_instance_shader_parameter("outfit",float(c.suit))
		player.rig.fabric.set_instance_shader_parameter("ribbon",float(c.hat))

## One in three carries a watch or a necklace.
const VALUABLES := 0.33

## What a beaten soldier leaves behind: one bag each, however often he gets up again.
func drop_from(who: Node3D) -> void:
	if who==null or who.has_meta("bagged"): return
	who.set_meta("bagged", true)
	drop(Vector2(who.global_position.x, who.global_position.z) - RL.CENTER)

func drop(pos: Vector2, deck_height:= -INF) -> void:
	var bag := {"x":pos.x,"z":pos.y,"money":randi_range(1,4),"loot":["watch","necklace"].pick_random() if randf() < VALUABLES*(2 if town.learned(16) else 1) else "","ammo":randi_range(2,5),
		"wood":randi_range(0,1),"scrap_metal":randi_range(0,1),"stone":randi_range(0,1)}
	# One soldier in each of the first two attacks carries the army's orders.
	var raid:Node=main.town_world.raid
	if not main.standalone and raid.active and not raid.garrison and not raid.river and not raid.report.get("orders_left",false):
		var stage:int=2 if main.day.second_done else 1
		if int(c.get("orders_dropped",0))<stage:
			c.orders_dropped=stage
			bag.orders=stage
	if is_finite(deck_height):bag.deck_height=deck_height
	c.drops.append(bag)
	works.bag(bag,true)

func collect(bag: Dictionary) -> void:
	if not c.drops.has(bag): return
	c.drops.erase(bag)
	if bag.loot not in ["watch","necklace",""]: bag.loot="watch"
	if bag.loot!="": c[bag.loot]=int(c.get(bag.loot,0))+1
	player.add_ammo("bananas",int(bag.ammo))
	town.book(int(bag.money),"finds","Collector’s change")
	var bits := ""
	for m in ["scrap_metal","wood","stone"]:
		if int(bag.get(m,0)) > 0:
			town.stock.add(m,1)
			bits += ", 1 %s" % ("metal" if m=="scrap_metal" else m)
	main.hud.toast("$%d, %d bananas%s%s" % [bag.money,bag.ammo,bits,", and a %s!" % bag.loot if bag.loot!="" else ""])
	if not main.standalone and int(bag.get("orders",0))>int(c.get("intel",0)): read_orders(int(bag.orders))
	elif not main.standalone and bag.has("next_attack"):
		var page=preload("res://scripts/ui/letter.gd").new().setup(["Captain,","Regroup for the next attack.","Bring dry socks this time."],"Gen. Bombardón","Day %d at %s • %s"%[int(bag.next_attack),main.day.GameClock.format_time(bag.get("attack_time",1380)),bag.get("attack_route","Plantation road")],main.story.card.close)
		main.story.card.open(func():return {"title":"Army orders","screen":page,"keys":page.key},page.queue_free)
	if c.drops.is_empty() and main.story.has("raid_1") and not c.get("looted",false):
		c.looted = true
		main.story.say("That's the lot. Sell watches and necklaces to Captain Hale at the dock.", 7.0)
	works.refresh()

## Orders found on a soldier: the first says when they'll be back, the second warns of the garrison.
const ORDERS := [
	["Attack the new village at the old plantation. If unsuccessful, attack again with 8 troops at 11 pm tomorrow.", "Troops return tomorrow at 11 pm"],
	["If unsuccessful, send a garrison of 24 soldiers to retake the village in two days, at 11 pm.", "A garrison of 24 in two days"]]
func read_orders(stage:int) -> void:
	c.intel=maxi(stage,int(c.get("intel",0)))
	var o:Array=ORDERS[stage-1]
	if stage==2:
		var due=main.day.garrison_day()
		o=["Send the garrison to retake the village on Day %d, at 11 pm."%due,"Garrison • Day %d at 11 pm"%due]
	if main.day.prologue():
		o=["After their first export payment, send a garrison at 11 pm every third night. Approach by road or by water.","The next raid waits for your first successful export"]
	if main.standalone:
		o=["Take the plaza flag.", main.estate.forecast()]
	var page=preload("res://scripts/ui/letter.gd").new().setup(["Captain,",o[0],"Do not disappoint me again."],"Gen. Bombardón",
		o[1]+(". Check Settlement → Defense." if main.standalone else ". The countdown starts after payment." if main.day.prologue() else ". The countdown is top right."),main.story.card.close)
	main.story.card.open(func() -> Dictionary: return {"title":"Army orders","screen":page,"keys":page.key,"close":"Get ready"},page.queue_free)

func valuables() -> int:
	return int(c.watch)*int(town.SALES.watch[1])+int(c.get("necklace",0))*int(town.SALES.necklace[1])

func sell_valuables() -> void:
	var value:=valuables()
	if value<=0: return
	c.watch=0
	c.necklace=0
	town.book(value,"finds","Valuables sold to Hale")

func take_seal() -> void:
	c.seal = true
	works.refresh()
	main.hud.toast("Brass seal recovered • B to place a water pump by the river")

func church_plan() -> void:
	main.story.card.open(func(): return sheet("Church • 8 hours",[project_item("church")]))

func interactions(add: Callable) -> void:
	if main.story.has("raid_1") and not c.projects.has("church"):
		add.call("church_site","Build church",VL.CHAPEL+Vector2(6,0),3.,0.,church_plan)
	if main.company: main.company.interactions(add)
	turrets.interactions(add)
	if c.get("shipping",false):
		add.call("office_ledger","Open company office",Vector2(-8.3,58.1),2.4,0.,open_tab.bind("Office"),1.5)
	if world.raid.active and world.raid.opening and player.mag+player.reserve<=0 and town.crafted.has("38_revolver"):
		add.call("spares","Take six spare bananas",VL.BOULDER,3.5,0.,player.add_ammo.bind("bananas",6),-4.)
	quests.interactions(add)
	for piece in main.build_grid.furniture.values():
		if piece.def.base_id == "workbench":
			var at: Vector3 = piece.global_position
			if absf(player.global_position.y-at.y) < 2.5:
				add.call("bench"+str(piece.key),"Use the workbench",Vector2(at.x,at.z)-RL.CENTER,2.3,0.0,main.story.open_workbench.bind(at))
	for i in c.drops.size():
		var bag: Dictionary = c.drops[i]
		add.call("bag_"+str(i),"Read army orders and collect loot" if not main.standalone and (bag.has("orders") or bag.has("next_attack")) else "Collect bananas, cash and valuables",Vector2(bag.x,bag.z),2.5,0.0,collect.bind(bag),-1.0)


func builder() -> Dictionary:
	var candidates:Array=town.present().filter(func(p):return p.bonked<=0 and p.state!="driving")
	for p in candidates:
		if p.id=="ines": return p
	return {} if candidates.is_empty() else candidates[0]

func handoff() -> void:
	var worker:=builder()
	if worker.is_empty() or town.alarm or not main.company.near(RL.CENTER+worker.pos,3.): return
	c.builder=worker.id
	complete("church")

func welcome() -> void:
	if not main.company.near(RL.CENTER+VL.FAMILY,3.2): return
	if project_item("home").off!="":
		main.story.say("NENA   /   We’ll wait here. Build two sheltered beds on the marked lot between the houses. "+project_item("home").off,7.)
		return
	complete("home")
	main.story.say("NICO   /   It’s ready? Come on, Nena. Tonight we can unpack!",6.)

func staffed() -> bool:
	if c.get("charter",false) and town.Freight.instruction(town)!="": return false
	return town.with_job("guard").size()>=2 and not town.with_job("farmer").is_empty()

func graduated() -> bool:
	return c.get("briefed",false) and town.trade.contracts.any(func(o):return o.state=="done") and (c.get("charter",false) or c.get("reinvested",false))

func export_hint()->String:
	if main.standalone: return main.estate.hint()
	var seconds=float(c.get("guidance",0))
	if seconds<30:return "Keep citizens from leaving • L → Settlement → Buildings shows shortages. B to build. Captain Hale sells materials."
	if seconds<60:return "Short of cash or supplies? Follow the road inland and explore for materials and valuables."
	return "Explore inland now for specialists, friendly villages, soldiers to drive away and new citizens."

func lesson() -> String:
	if main.standalone: return main.estate.hint()
	if c.get("charter",false) and not town.trade.contracts.any(func(o):return o.state=="done"):
		var step:String=town.Freight.instruction(town)
		if step!="": return step
		if town.trade.open_contracts().is_empty():
			if town.trade.offers.any(func(o):return o.get("starter",false)): return "L → Commerce → Shipping • Sign and load 20 crates to Havana"
			return "L → Commerce → Shipping • Choose a buyer or wait for fresh offers at midnight"
	if c.has("guidance"):return export_hint()
	if not c.get("briefed",false): return "M → Explore inland now   •   L → Commerce → Shipping to sell 20 crates to Havana."
	if not staffed(): return "L → Settlement → Hiring • Assign a farmer and two guards"
	var tr=town.trade
	if tr.contracts.is_empty(): return "L → Commerce → Shipping   •   Sign the first order: 20 crates to Havana on the next schooner."
	# Signed: the farmers fill the boat by themselves, so go and see what's out there.
	if town.with_job("farmer").is_empty(): return "L → Settlement → Hiring • Assign a farmer, or nobody fills your order"
	if c.get("bay","")=="home" and not tr.open_contracts().is_empty():return "Explore inland while your first order travels. L → Commerce → Manifest tracks cargo."
	if not explored():
		return "Go exploring! Find other villages and specialists on foot   •   M opens the map"+("   •   G rides Canela" if main.company.s.horse else "")
	if tr.open_contracts().is_empty() and not tr.offers.is_empty(): return "L → Commerce → Shipping   •   Sign your next order"
	if tr.contracts.any(func(o):return o.state=="done") and not c.get("reinvested",false): return "Plant another tree or expand the field   •   Captain Hale sells banana crates"
	return "Explore to find villages • K opens your company" if main.company.s.invited else "Visit Remedios to explore for villages"

## Have you found anyone out there yet?
func explored() -> bool:
	var co=main.company
	if co.s.discovered: return true
	var league=co.competition
	return league.active and (league.s.villages.any(func(v):return v.seen[0]) or league.s.heroes.any(func(h):return int(h.found)>=0 and int(h.get("by",-1))==0))

func ready_at_pier(order:Dictionary) -> int:
	var tr=town.trade
	return town.crates_at("ship").filter(func(x):return tr.matches(x,order) and tr.origin(x)==order.get("source","port") and tr.would_land(x,tr.port(order.port))).size()

func starter_preview() -> Dictionary:
	var tr=town.trade
	if c.get("charter",false):
		for offer in tr.offers:
			if offer.get("starter",false):
				var preview:Dictionary=offer.duplicate(true)
				preview.id=-1
				return preview
	var next:int=tr._next_id
	var order:Dictionary=tr.starter(0,tr.sure_day(4))
	tr._next_id=next   # only a look: signing makes the real one
	order.id=-1
	return order

## The daily charter opens with 20 and 40 crates. Preserve legacy starter orders.
func sign_lesson() -> void:
	if c.get("charter",false) and not staffed(): return
	var tr:RefCounted=town.trade
	if not tr.open_contracts().is_empty() or tr.contracts.any(func(o):return o.state=="done"): return
	if c.get("charter",false):
		for offer in tr.offers:
			if offer.get("starter",false):
				if tr.accept(offer.id):
					town.route_harvest(false)
					tr.set_loading(offer.id)
					main.story.say(export_hint(),10.)
				return
		return
	tr.offers=tr.offers.filter(func(o):return not o.get("starter",false))
	town.route_harvest(false)
	var day:int=tr.sure_day(4)
	var order:Dictionary=tr.starter(0,day)
	tr.offers.push_front(order)
	tr.offers.insert(1,tr.starter(1,day+1))
	tr.accept(order.id)
	tr.set_loading(order.id)
	main.story.say(export_hint(),10.)

func economy() -> void:
	c.briefed=true
	if c.get("charter",false) and town.Freight.instruction(town)!="":
		open_tab("Production" if town.storage_limit()==0 else "Logistics")
		return
	if not main.company.s.invited and not c.has("bay"):
		main.company.s.invited=true
		main.company.competition.launch()
	switch_tab("Shipping")
	if main.management.active and not main.story.card.is_open:
		var panel=main.management.panel
		if not panel.visible or panel.page!="Shipping": panel.open("Shipping")
	else: main.story.card.open(book)

func shipping(items:Array) -> void:
	var tr=town.trade
	var live:bool=c.get("shipping",false)
	var wages:int=town.daily_wages()
	var net:int=4*tr.spot_price()-wages
	band(items,"01    Export desk    /    Next sailing   "+Paper.when(tr.next_sailing()),"Money")
	items.append({"line":"Village wages    $%d / day"%wages,"value":"Full galley after wages    %s / day"%preload("res://scripts/ui/paper.gd").dollars(net),"tip":"Four regular sales at the dock cover at most $%d. Exports pay more, but the cash arrives later."%(4*tr.spot_price())})
	if not live:
		items.append({"say":"Make Chencho and Tomás farmers to restore the grove and open the dock."})
		return
	if current()=="" and not c.get("briefed",false): items.append({"text":"Chapter 2   •   Start the export lesson","do":economy})
	elif c.get("briefed",false): items.append({"say":lesson(),"size":16})
	items.append({"line":"Galley    $%d / crate   •   %d / 4 sold today"%[tr.spot_price(),tr.spot_today],"value":"Immediate cash    •    $%d daily limit"%(4*tr.spot_price()),"tip":"Only surplus fruit sells while filling orders. Keep enough cash to pay workers before the ship arrives."})
	if c.get("briefed",false) and (not c.get("charter",false) or tr.offers.any(func(o):return o.get("starter",false))) and tr.open_contracts().is_empty() and not tr.contracts.any(func(o):return o.state=="done"):
		var first:Dictionary=starter_preview()
		table(items,["Buyer","Crates","Payout","Last loading opportunity"],[["Havana",first.crates,"$%d"%tr.total(first),Paper.when(tr.last_sailing(first))]])
		items.append({"row":"Havana   •   $%.2f per crate"%first.price,"tag":"Schooner • 16 h","buttons":[{"text":"Sign and load","width":160.,"do":sign_lesson,"off":not staffed(),"tip":"The deadline begins at signing. The schooner sails when ready. Payment arrives on its return."}]})
	for order in tr.open_contracts():
		items.append({"row":"%s    %d / %d landed    •    $%.2f per crate"%[order.city,order.landed,order.crates,order.price],"tag":"Need %d"%tr.still_needed(order),"buttons":[{"text":"Loading" if tr.loading==order.id else "Load","on":tr.loading==order.id,"do":tr.set_loading.bind(order.id),"tip":"Deadline   "+preload("res://scripts/ui/paper.gd").when(order.due)}]})
		items.append({"line":"Due   "+preload("res://scripts/ui/paper.gd").when(order.due),"value":"Last sailing   "+preload("res://scripts/ui/paper.gd").when(tr.last_sailing(order))})
		var eligible:=ready_at_pier(order)
		table(items,["Ordered","Fresh at pier","Shortfall","Payment"],[[order.crates,eligible,maxi(0,tr.still_needed(order)-eligible),"$%d on full delivery"%tr.total(order)]])
	for voyage in tr.voyages:
		items.append({"line":"%s   •   %d crates at sea"%[voyage.city,voyage.good],"value":"Arrival   "+preload("res://scripts/ui/paper.gd").when(voyage.arrive)})
	if main.management.active and main.management.speed==0 and tr.loading!=0:
		items.append({"row":"Dispatch   •   Time is paused","buttons":[{"text":"Run village at 1×","width":178.,"on":true,"do":resume_map},{"text":"Run at 2×","width":132.,"do":resume_map.bind(2)}]})
	items.append({"row":"Sail when fully loaded","buttons":[{"text":"Contracts & arrivals","width":190.,"do":main.cables.open.bind("board")},{"text":"Sales & reserves","width":164.,"do":main.story.crew_book.open.bind(main.story,"Sales & profit")}]})
	band(items,"02    Harvest & transport    /    Fresh crates","Crates")
	table(items,["Ground","Store","Cart","Pier","At sea"],[[town.count("loose"),town.count("store"),town.count("cart"),town.count("ship"),town.count("sea")]])
	harvest_controls(items)

func harvest_controls(items:Array) -> void:
	var n:int=town.plants().size()
	var grow:bool=c.get("replant",false)
	var tip:="Replant sends crates to storage for farmers until all plots are filled. Surplus goes to the dock. Selecting a route enables delivery and clears manual reserves."
	items.append({"row":"Harvest destination","tag":"%d queued"%town.suckers,"buttons":[{"text":"Dock","tip":tip,"on":not grow,"width":120.,"do":town.route_harvest.bind(false)},{"text":"Replant","tip":tip,"on":grow,"width":120.,"do":town.route_harvest.bind(true)}]})
	band(items,"03    Growth    /    %d of %d plots   •   %d crates per mature day"%[n,town.capacity(),floori(n*1440.*town.yield_size()/town.grow_minutes())],"Plants")
	var field_actions = [{"text":"Plant on map","width":148.,"do":map_action.bind("field")}]
	if main.standalone:
		field_actions.append({"text":"Manage transport","do":open_tab.bind("Logistics")})
	else:
		field_actions.append({"text":"Buy Canela   $%d"%town.price("donkey") if not main.company.s.horse else "Canela owned","width":176.,"off":main.company.s.horse or town.money<town.price("donkey")+town.wages_due(),"do":main.company.purchase.bind(true)})
	items.append({"row":"Field & transport","buttons":field_actions})
	for action in main.story._sucker_items():
		action.tip=action.get("note","")
		action.erase("note")
		items.append(action)

func start_staffing() -> void:
	c.briefed=true
	main.story.open_crew()
