extends "res://tests/test_hq_controls.gd"

func snapshot(label):
	for i in 5:await process_frame
	var scroll=g.ui.scroll
	if g.page:verify(scroll.get_h_scroll_bar().max_value<=scroll.size.x+2,"No horizontal overflow in "+label)
	if DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://course-"+label+".png")

func place_suggested_grove(count):
	verify(g.build.selected=="farm" and g.build.grove_sites.size()==count,"Suggested grove sites remaining • %d"%count)
	if not g.build.grove_sites:return
	var site=g.build.grove_sites[0]
	var pixel=g.camera.unproject_position(g.land.ground(site+Vector2(2,1)))
	var move=InputEventMouseMotion.new()
	move.position=pixel
	root.push_input(move,true)
	await process_frame
	for down in [true,false]:
		var event=InputEventMouseButton.new()
		event.position=pixel
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		root.push_input(event,true)
	for i in 3:await process_frame
	verify(g.s.buildings.any(func(b):return b.kind=="farm" and g.pos(b)==site),"Click queues a ten-tree block on the marked site")

func place_near(site):
	for step in range(0,40):
		for x in range(-step,step+1):
			for z in [-step,step]:
				var pt=site+Vector2(x,z)
				if not g.build.problem([pt]):return g.build.commit([pt])
	return false

func navigation():
	g.show_page("Hiring")
	for i in 3:await process_frame
	var panel=g.ui.sidebar
	verify(panel.links.get_children().map(func(b):return panel.sections.find_key(b))==["Company","Operations","Research lab","Commerce","Settlement","Republic"],"Journal sections in order")
	for group in panel.sections:
		await click(panel.sections[group])
		var pages=panel.PAGES[group]
		verify(g.page==pages[0],"Open first destination of "+group)
		var visible=panel.navigation.get_children().filter(func(b):return b.is_visible_in_tree())
		if group in ["Operations","Research lab"]:
			verify(not visible and panel.links.is_visible_in_tree(),group+" needs no secondary row")
			verify(panel.tabs.Skills.is_visible_in_tree() and button(panel,"Journal guide")!=null,group+" keeps header shortcuts")
			continue
		verify(visible==pages.map(func(k):return panel.tabs[k]),"Destinations under "+group)
		for child in pages:
			await click(panel.tabs[child])
			verify(g.page==child and panel.tabs[child].is_visible_in_tree() and panel.group_of(child)==group,"Open "+child+" and retain "+group)
	await click(panel.sections.Commerce)
	# Two compact offers may fit entirely on screen. Expand one for scrolling.
	if button(g.ui.body,"Details"):await click(button(g.ui.body,"Details"))
	g.ui.scroll.scroll_vertical=120
	var previous=g.ui.scroll.scroll_vertical
	await click(panel.tabs.Fleet)
	await click(panel.tabs.Shipping)
	verify(previous>0 and g.ui.scroll.scroll_vertical==previous,"Restore Shipping position from Fleet")
	panel.sections.Company.grab_focus()
	await key(KEY_RIGHT)
	await key(KEY_ENTER)
	verify(g.page=="Production" and panel.sections.Operations.has_focus(),"Keyboard selects Operations with visible focus")
	await key(KEY_K)
	verify(g.page=="Recruiting" and panel.tabs.Recruiting.is_visible_in_tree(),"K opens Recruiting under Republic")

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	for i in 4:await process_frame
	# The guided landing leaves two armed guards on the front path.
	for p in g.workers("guard"):p.watch="road"
	for x in [-4,4]:g.place("barricade",Vector2(x,-18))
	g.s.wood=48
	g.town.founding_village()
	g.economy.recompute()
	g.paused=true
	g.s.trade_intro="shipping"
	g.s.stone=6 # Same stock as the guided landing after the first warehouse.
	g.show_page("Shipping")
	await snapshot("Shipping")
	await click(button(g.ui.lesson_body,"Build more trees"))
	verify(g.page=="Build" and not g.build.materials,"Choose the grove in Buildings")
	await click(button(g.ui.body,"Place Banana grove"))
	await place_suggested_grove(2)
	verify(g.s.trade_intro=="shipping" and g.build.selected=="farm","Keep planting before signing")
	var path=OS.get_temp_dir()+"/estate-first-sale-%d.save"%OS.get_process_id()
	verify(g.write_save(path) and g.load_game(path),"Save between groves")
	DirAccess.remove_absolute(path)
	g.paused=true
	g.show_page("Shipping")
	await click(button(g.ui.lesson_body,"Build more trees"))
	await click(button(g.ui.body,"Place Banana grove"))
	await place_suggested_grove(1)
	verify(not g.build.selected,"Second grove exits placement")
	await click(button(g.ui.pop,"Return to Shipping"))
	verify(g.page=="Shipping" and g.s.trade_intro=="contracts","Move from capacity to contract comparison")
	await snapshot("Quotes")
	verify(g.economy.insights.reachable==60 and floori(g.economy.insights.crop)==240,"Both planted groves immediately contribute to 240 crates per day")
	var first_offer=button(g.ui.body,"Sign")
	verify(first_offer and g.ui.scroll.get_global_rect().encloses(first_offer.get_global_rect()),"Page two shows the first contract")
	verify(g.ui.body.find_children("*","Label",true,false).any(func(l):return l.text=="Sailing"),"Compare departure days before signing")
	var overview=g.ui.scroll.scroll_vertical
	await click(button(g.ui.lesson_body,"See sailing dates"))
	var quote_labels=g.ui.body.find_children("*","Label",true,false).map(func(l):return l.text)
	verify("Listed price" in quote_labels and "Net revenue" in quote_labels and not button(g.ui.body,"Details"),"Listed and boosted contract terms with calendar always visible")
	verify(g.ui.scroll.scroll_vertical>=overview and g.ui.scroll.get_global_rect().encloses(button(g.ui.body,"Sign").get_global_rect()),"The guide opens the first offer calendar with the signature visible")
	await click(button(g.ui.body,"Sign"))
	verify(g.s.econ.signed.size()==1 and g.s.trade_intro=="cart","Sign without being given a free cart")
	await snapshot("Signed")
	await click(g.ui.sidebar.sections.Operations)
	await snapshot("Operations")
	await click(button(g.ui.lesson_body,"Show vehicles"))
	verify(g.ui.scroll.scroll_vertical>0,"Vehicle lesson jumps to the purchase section")
	await snapshot("FirstCart")
	await click(button(g.ui.body,"Buy Donkey cart"))
	verify(g.s.trade_intro=="cart_bought" and g.economy.insights.haul>0,"Purchase staffs the dock route and updates rate")
	verify(g.ui.lesson_body.find_children("*","Label",true,false).any(func(l):return "First payment pending" in l.text),"Cart purchase distinguishes transport from payment")
	var summary=g.ui.lesson_body.find_children("*","Label",true,false).map(func(l):return l.text)
	verify("$670" in summary and "Crates sold" in summary and "Expected net revenue" in summary and "240 crates / week" in summary,"Capex and contract summary")
	var order=g.s.econ.signed[0]
	var balance=g.economy.project(1+floori(order.due/24.)-floori(g.now()/24.)).back().close
	verify("%d crates"%balance in summary and "$%d after shares"%roundi(order.n*order.price) in summary,"End stock and expected revenue match order forecast")
	verify(g.write_save(path) and g.load_game(path),"Resume after buying the first cart")
	DirAccess.remove_absolute(path)
	g.paused=true
	g.show_page("Logistics")
	verify(g.s.trade_intro=="cart_bought" and g.s.first_sale_groves+g.s.first_sale_cart==670 and is_same(g.s.first_sale_orders[0],g.s.econ.signed[0]),"First sale keeps actual spending and follows the restored contract")
	await snapshot("Cart")
	await click(button(g.ui.body,"Next"))
	verify(g.page=="Settlement" and g.s.trade_intro=="services","Review departure risk before scouting")
	await snapshot("Needs")
	g.return_on_foot=true
	await click(button(g.ui.lesson_body,"Place Chicken coop"))
	verify(not g.third and not g.page and g.build.selected=="coop","Food placement above the estate")
	verify(g.build.commit([Vector2(10,0)]) and g.page=="Settlement","Queue food and return to resident needs")
	var needs=g.ui.body.find_children("*","Label",true,false).map(func(l):return l.text)
	verify("+14" in needs and "Planned" in needs and g.s.food<12,"Food ledger projects the queued chicken coop without granting food early")
	await click(button(g.ui.lesson_body,"Place Well"))
	verify(not g.third and not g.page and g.build.selected=="well","Service button opens well placement above the estate")
	await key(KEY_TAB)
	verify(g.third and g.build.selected=="well","Keep the well when changing view")
	await key(KEY_TAB)
	verify(g.build.commit([Vector2(18,0)]) and g.page=="Settlement","Queue water")
	verify(g.s.stone==1 and not g.build.can_afford(g.Catalog.ITEMS.cottage,1),"Cottage is short of stone")
	await click(button(g.ui.lesson_body,"Buy materials"))
	verify(g.page=="Build" and g.build.materials,"Guide goes to the material counter")
	await click(button(g.ui.body,"Buy 10 stone"))
	verify(g.s.stone==11,"Hale delivered materials")
	await click(button(g.ui.lesson_body,"Buildings"))
	await click(button(g.ui.body,"Place Cottage"))
	verify(g.build.commit([Vector2(28,0)]) and g.s.stone==9,"Place cottage with new materials")
	verify(not button(g.ui.lesson_body,"Next") and g.ui.coach.service_needed(g)=="church","Housing alone cannot finish the needs lesson")
	await click(button(g.ui.lesson_body,"Buy materials"))
	await click(button(g.ui.body,"Buy 10 stone"))
	await click(button(g.ui.body,"Buy 10 wood"))
	await click(button(g.ui.body,"Buy 10 wood"))
	await click(button(g.ui.lesson_body,"Place Church"))
	verify(place_near(Vector2(38,6)) and g.page=="Settlement","Place a church for happiness")
	var before_tower=[g.s.cash,g.s.wood,g.s.stone,g.build.structure_work()]
	await click(button(g.ui.lesson_body,"Instant build Watchtower"))
	await key(KEY_F)
	verify(g.build.instant() and not g.build.can_toggle(),"The watchtower lesson requires an instant build")
	verify(place_near(Vector2(7,-12)) and g.page=="Settlement","Place the watchtower near the road")
	verify([g.s.cash+380,g.s.wood+10,g.s.stone+2,g.build.structure_work()]==before_tower and not g.build.instant(),"Tower costs 4x cash and normal materials, leaving earlier work unchanged")
	verify(g.town.queued_services().defense==0 and g.town.defense==8 and g.combat.warning_hours()==.5,"Instant tower contributes defense immediately")
	await click(button(g.ui.lesson_body,"Assign Lupe"))
	var lupe=g.workers("guard").front()
	verify(lupe.watch=="tower" and g.town.queued_services().defense==0 and g.town.defense==8 and g.combat.warning_hours()==2,"Instant post immediately grants early warning")
	verify(g.ui.needs[2][1].text=="Food 6/12 (20)" and g.ui.needs[4][1].text=="Defense 8/12","HUD previews only pending services in parentheses")
	verify(g.ui.header.size.x<=root.get_visible_rect().size.x,"All projected service totals fit the header")
	if g.s.wood<12:
		await click(button(g.ui.lesson_body,"Buy materials"))
		await click(button(g.ui.body,"Buy 10 wood"))
	for j in 4:
		await click(button(g.ui.lesson_body,"Place Barricade"))
		verify(place_near(Vector2(-7-j*3,-13)),"Barricade covers one more point of defense")
	verify(g.build.structure_work()/g.build.rate("builder")<g.town.departure_grace() and g.s.cash>0,"Founders can afford all services before the first departure")
	g.build.tick(60.)
	g.town.stats()
	g.economy.recompute()
	verify(not g.town.shortages and g.town.defense==12 and g.s.happy==26 and g.combat.warning_hours()==2,"All five needs covered and lookout reports enemy approach")
	verify(g.s.food>=12 and g.s.water>=12 and g.s.beds==15 and g.economy.insights.reachable==60,"Completed facilities and 60 connected trees")
	await click(button(g.ui.lesson_body,"Next"))
	verify(g.page=="Villages" and g.s.trade_intro=="scout","Review scout mission")
	await snapshot("Scouts")
	verify(g.sites("scout").is_empty() and g.council.search_time()==72.,"Scout works directly after assignment")
	await snapshot("Survey")
	var plan=g.ui.sidebar.plan
	plan.toggle(g,g.workers("scout").front())
	verify(not plan.commit(g) and g.council.search_time()==72.,"Do not let a lone scout switch away from the required village search")
	plan.clear()
	var trainee=g.workers("builder").front()
	trainee.shift=g.now()
	await click(button(g.ui.lesson_body,"Assign a specialist scout"))
	var scout_cell=g.ui.body.find_children("*","Button",true,false).filter(func(b):return b.get_meta("person",-1)==trainee.id and b.get_meta("job","")=="scout").front()
	verify(not scout_cell.disabled,"One resident may switch to scouting for the lesson")
	await click(scout_cell)
	await click(button(g.ui.body,"Confirm assignments"))
	verify(g.page=="Villages" and trainee.role=="scout" and trainee.scout_focus=="specialist" and g.s.get("scout_shift_used",false),"The second scout starts a specialist search and returns to the report")
	await click(button(g.ui.lesson_body,"Scouts dispatched"))
	verify(not g.s.get("trade_intro") and not g.page,"Finish guide with a village scout")
	g.show_page("Defense")
	await click(button(g.ui.body,"Lupe • Tower"))
	var card=g.landing.drill.card
	verify(card.is_open and card.choose("Front path"),"Choose a guard from Defense and leave the tower")
	verify(g.town.defense==12 and g.combat.warning_hours()==.5,"Reassigning a lookout keeps the guard level but removes the early warning")
	verify(card.choose("Watchtower") and card.choose("Tower 1"),"Choose a specific guard tower from the old campaign post picker")
	card.close()
	await process_frame
	var tower=g.sites("tower").front()
	var feet=g.land.bodies[lupe.id].body.position
	verify(lupe.post==tower.id and g.town.defense==12 and absf(feet.y-g.land.ground(g.pos(tower)).y-g.town.Posts.deck_height())<.1,"The lookout stands on the selected deck")
	await click(button(g.ui.body,"Beto • Front"))
	verify(card.choose("Watchtower") and not card.choose("Tower 1") and g.town.defense==12,"Another guard cannot occupy the same tower")
	card.close()
	await navigation()
	for key in ["Hiring","Research","Production","Ledger","Shipping","Logistics","Build","Settlement","Defense"]:
		g.show_page(key)
		await snapshot(key+"Main")
		if key=="Hiring":
			var cell=g.ui.body.find_children("*","Button",true,false).filter(func(b):return b.get_meta("job","")=="guard" and not b.disabled).front()
			cell.grab_focus()
			await create_timer(.32,true,false,true).timeout
			verify(is_instance_valid(cell.popup) and cell.popup.global_position.x>=g.ui.sidebar.size.x,"Fixed job preview clears the roster")
			await snapshot("JobCompare")
			await click(button(g.ui.body,"Farm ·"))
			verify(g.ui.coach.review==0,"Farm heading opens the level tables")
			await snapshot("Farmer")
			await click(button(g.ui.body,"Return to assignments"))
			verify(g.ui.coach.review==-1,"Return to the actual workforce")
		if key in ["Shipping","Logistics"]:
			g.ui.scroll.scroll_vertical=100000
			await snapshot(key+"Bottom")
		if key=="Research":
			var tree=g.ui.body.get_child(-1)
			var event=InputEventMouseButton.new()
			event.button_index=MOUSE_BUTTON_LEFT
			event.position=tree._at("Plantain")
			event.pressed=true
			tree._gui_input(event)
			verify(g.town.desk.target=="Plantain","Tree chooses the actual research project")
	g.show_page("Ledger")
	await snapshot("Index")
	await click(button(g.ui.sidebar,"Journal guide"))
	await click(button(g.ui.body,"Next   •   Operations"))
	verify(g.ui.coach.guiding and g.page=="Production","Guide moves through the live journal")
	await click(button(g.ui.body,"Close guide"))
	verify(not g.ui.coach.guiding,"Leave guide without losing the current page")
	g.close_page()
	await click(g.ui.view_button)
	verify(g.third and not g.paused,"Visible button resumes on foot from paused overhead")
	var other=g.place("tower",Vector2(19,-12))
	g.landing.drill.post(lupe,"tower",other.id)
	verify(g.write_save(path) and g.load_game(path),"Save and load guard orders")
	DirAccess.remove_absolute(path)
	lupe=g.workers("guard").front()
	verify(lupe.post==other.id and g.town.defense==14,"One lookout, two towers and no double count on reload")
	g.s.defense.due=g.now()+2.
	g.s.defense.warned=false
	g.combat.tick(.25)
	verify(g.ui.pop.visible and g.ui.dialog.get_child(0).text.contains("Lupe spotted"),"The lookout issues the incoming raid alert two hours early")
	g.ui.pop.hide()
	g.start_home("infantry",5)
	var lookout=g.combat.friends.filter(func(a):return a.person.id==lupe.id).front()
	verify(lookout.tower and g.combat.planar(lookout.position)==g.pos(other),"Guard defends from the exact assigned tower in combat")
	print("SUMMARY ",failures," errors")
	quit(failures)
