extends SceneTree
## Drive the visible journal on the real standalone scene.
var failures=0
var panel

func check(ok,info):
	print("PASS " if ok else "FAIL ",info)
	if not ok: failures+=1

func press(text):
	for b in panel.body.find_children("*","Button",true,false):
		if b.text.begins_with(text) and not b.disabled:
			b.pressed.emit()
			return true
	return false

func check_controls(root_node):
	for node in root_node.find_children("*","Button",true,false):
		if not node.is_visible_in_tree(): continue
		var face=node.get_theme_stylebox("normal")
		if face is StyleBoxFlat and face.bg_color==Color("e7d6ad"): return false
		if node.has_meta("journal_tab") and node.size.y<32: return false
	return true

func _initialize():
	if DisplayServer.get_name()=="headless":
		load("res://scripts/fx/sfx.gd").muted=true
	play.call_deferred()

func play():
	var m=load("res://scenes/standalone.tscn").instantiate()
	m.save_path="user://estate_journal_test.json"
	root.add_child(m)
	current_scene=m
	for i in 8: await physics_frame
	m._enter_settlement(true)
	panel=m.management.panel
	var t=panel.office.town
	var journal=panel.estate_journal
	var field=m.management.field
	var bars=panel.office.desk.journal_bars
	check(panel.ledger(t).profit.size()==7,"Ledger spans the same seven days as orders")
	check(panel.sections.keys()==["Company","Operations","Research lab","Commerce","Settlement","Republic"],"Six economic journal sections")
	for section in panel.sections:
		panel.sections[section].pressed.emit()
		check(panel.page==journal.PAGES[section][0],section+" home")
		for tab in journal.PAGES[section]:
			panel.tabs[tab].pressed.emit()
			if tab=="Build":
				check(field.visible and m.build_mode.enabled and not paused,"Build opens live placement")
				m.campaign.open_tab("Settlement")
				continue
			await process_frame
			await process_frame
			check(check_controls(panel),tab+" uses the shared journal controls")
			check(panel.page==tab and panel.body.get_child_count()>0 and panel.visible,tab+" page")
			check(panel.scroll.get_h_scroll_bar().max_value<=panel.scroll.size.x+1,tab+" fits")
	panel.open("Markets")
	var report_cash=t.money
	check(press("New Orleans") and panel.get_meta("market_city","")=="new_orleans","Select a city from the quote board")
	var X=preload("res://scripts/estate/exchange.gd")
	check(press("Buy report") and t.money==report_cash-X.REPORT_COST and X.report_until(t,"new_orleans")==7,"Buy the selected city's daily price estimates")
	await process_frame
	await process_frame
	check(panel.scroll.get_h_scroll_bar().max_value<=panel.scroll.size.x+1,"Per-order probabilities fit the journal")
	check(press("Havana") and X.report_until(t,"havana")==0,"Forecast purchase is city-specific")
	panel.sections.Company.pressed.emit()
	panel.tabs.Newspaper.pressed.emit()
	check(panel.page=="Newspaper" and not press("Markets") and not press("Meteorology") and not press("Contracts"),"The Gazette has no duplicate shortcut strip")
	panel.sections["Research lab"].pressed.emit()
	panel.tabs.Meteorology.pressed.emit()
	check(panel.page=="Meteorology" and panel.body.get_child_count()>2,"Meteorology has a dedicated tab")
	panel.sections.Commerce.pressed.emit()
	panel.tabs.Shipping.pressed.emit()
	check(panel.page=="Shipping","Commerce exposes contracts directly")
	panel.open("Hiring")
	var crew=panel.body.find_children("*","Button",true,false).filter(func(b):return b.get_meta("job","")=="farmer")
	check(crew.size()==12 and crew[0].text.begins_with("+2% yield") and crew[2].text.begins_with("+1% yield"),"Farmer cells display yield")
	check(t.growth_label().contains("Farmers +8%") and not crew[0].tooltip_text.contains("crates per day"),"Shared growth total and farmer tip")
	var farmer=t.with_job("farmer")[0]
	var xp=farmer.id+"farmer"
	t.civic.xp[xp]=16
	panel.refresh()
	check(t.farmer_levels()==9 and t.job_output(farmer,"farmer")=="+3% yield","Level 3 adds its full yield to the team")
	var rival=m.company.competition.s.firms[1].duplicate(true)
	rival.home_route={"kind":"small"}
	preload("res://scripts/town/rival_workforce.gd").sync(rival)
	check(rival.driver_level==2 and rival.farmer_levels==8 and rival.cycle==1440,"Rival drivers keep all growth levels")
	t.civic.xp.erase(xp)
	check(press("Farm · ") and journal.job_detail=="farmer","Job levels open from heading")
	check(press("Farm · ") and journal.job_detail=="","Job levels fold away")
	panel.open("Production")
	check(panel.body.find_child("CrateLedger",true,false)!=null,"Daily projections use the estate grid")
	for link in ["Plant trees","Increase storage","Vehicles","Fleet"]:
		m.campaign.open_tab("Production")
		var target={"Plant trees":"tree","Increase storage":"warehouse","Vehicles":"small","Fleet":"schooner"}[link]
		check(press(link) and field.visible and field.choices[field.index].key==target,"Improve "+link)
		for j in 3: await process_frame
		check(field.dock.get_rect().end.x<=field.size.x,link+" fits")
	m.campaign.open_tab("Shipping")
	for j in 3: await process_frame
	check(press("Exclusive (") and panel.scroll.scroll_vertical>0,"Jump to private offers")
	m.estate.state.reviewed.erase("Sealed bids")
	check(press("Bid history") and panel.page=="Sealed bids" and panel.get_meta("bid_history_open"),"Bid history shortcut")
	check("Sealed bids" not in m.estate.state.get("reviewed",[]),"History does not check off competitive offers")
	panel.open("Sealed bids")
	check(not panel.get_meta("bid_history_open") and "Sealed bids" in m.estate.state.reviewed,"Opening bids shows the current round")
	panel.open("Shipping")
	check(press("Vehicles") and field.visible and field.sections()[field.category]=="Vehicles","Shipping vehicles control")
	field.materials()
	check(panel.visible and panel.page=="Build","Open materials from live builder")
	var cash=t.money
	var wood=t.stock.count("wood")
	var bill=t.material_bill("wood",1)
	check(press("Buy 1 wood") and t.money==cash-bill and t.stock.count("wood")==wood+1,"Materials purchase updates actual stock")
	check(press("Return to builder") and field.visible and field.sections()[field.category]=="Vehicles","Return to the last building group")
	m.campaign.open_tab("Ledger")
	for i in 3:
		bars.rivals.get_child(i).pressed.emit()
		check(m.story.card.is_open and m.story.card._screen.index==i+1,"Rival meeting "+str(i+1))
		m.story.card.close()
	panel.open("Build")
	check(field.visible and m.build_mode.enabled and m.survivor.player_camera.current and m.management.build.current_def().id=="warehouse","Choose real warehouse in build mode")
	m.build_mode.set_enabled(false)
	for name in ["Hiring","Shipping","Lab"]:
		m.management.leave(true)
		m.campaign.open_tab(name)
		check(m.management.active and paused and panel.visible and panel.page==name,"On foot opens "+name+" in the paused estate journal")
	var finder=t.with_job("shipper")[0]
	check(t.assign(finder.id,"scout") and m.estate.assign_search(finder.id,"Specialist"),"Assign a scout")
	m.estate.resolve_searches(2)
	panel.open("Specialists")
	check(press("Open offer") and m.company.competition.ui.page=="Offer","Open a scouted specialist from Recruiting")
	for i in 4: await process_frame
	quit(1 if failures else 0)
