extends SceneTree
## Headless scene interaction. Send real events through the viewport and verify gameplay state.
var main
var office
var panel
var t
var errors=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func frames(n=3):
	for i in n: await process_frame

func key(code):
	var ev=InputEventKey.new()
	ev.physical_keycode=code
	ev.keycode=code
	ev.pressed=true
	root.push_input(ev,true)
	await process_frame
	ev=ev.duplicate()
	ev.pressed=false
	root.push_input(ev,true)
	await process_frame

func mouse(pos,button=MOUSE_BUTTON_LEFT):
	var move=InputEventMouseMotion.new()
	move.position=pos
	move.global_position=pos
	root.push_input(move,true)
	var ev=InputEventMouseButton.new()
	ev.position=pos
	ev.global_position=pos
	ev.button_index=button
	ev.pressed=true
	root.push_input(ev,true)
	ev=ev.duplicate()
	ev.pressed=false
	root.push_input(ev,true)
	await frames()

func words():
	var out=""
	for l in panel.body.find_children("*","Label",true,false): out+=l.text+" "
	return out

func body_button(prefix):
	for b in panel.body.find_children("*","Button",true,false):
		if b.text.strip_edges().begins_with(prefix) and b.is_visible_in_tree(): return b
	return null

func press(prefix):
	var b=body_button(prefix)
	if not b or b.disabled:return false
	panel.scroll.ensure_control_visible(b)
	await frames()
	if not is_instance_valid(b): b=body_button(prefix)
	if not b:return false
	var pos=b.get_global_rect().get_center()
	if not panel.scroll.get_global_rect().has_point(pos):return false
	await mouse(pos)
	return true

func intro():
	await key(KEY_ENTER)
	await frames(16)
	await key(KEY_L)
	await frames(26)
	check(office.active and panel.visible and panel.page=="Ledger","L opens Ledger first")
	check("Remedios" in words() and "plaza" in words(),"First visit names a destination and contact")
	await mouse(panel.sections.Operations.get_global_rect().get_center())
	await mouse(panel.tabs.Logistics.get_global_rect().get_center())
	check(panel.page=="Logistics" and "fishing" in words(),"Locked routes explain the fishing rescue")
	await key(KEY_ESCAPE)
	check(office.active and not panel.visible,"Escape closes only the journal")
	await key(KEY_TAB)
	await frames(24)
	check(not office.active and main.survivor.active,"Tab returns to the village")

func setup_company():
	main.story._accept()
	main.story.card.close()
	main.story.beats.merge({"raid_1":true,"welcomed":true},true)
	main.day.first_due=-2.
	main.day.raided=true
	t.civic.merge({"shipping":true,"briefed":true,"bay":"home","crew":[0,1],"sharing":1,"partners":1,"first_defense":true},true)
	t.money=60000
	t.hire("chencho","farmer")
	main.company.s.invited=true
	main.company.competition.launch()

func journal():
	await key(KEY_L)
	await frames(24)
	for pair in [[KEY_0,.5],[KEY_2,2.],[KEY_3,4.],[KEY_1,1.]]:
		await key(pair[0])
		check(not paused and Engine.time_scale==pair[1] and office.speed==pair[1],"Live management speed ×"+str(pair[1]))
	await key(KEY_SPACE)
	check(paused and office.active,"Pause without closing")
	var stamp=t.trade.now()
	check(panel.sections.size()==5,"Five journal sections")
	panel.start_guide()
	for i in panel.TOUR.size():
		await frames()
		check(panel.page==panel.TOUR[i] and "Journal guide" in words(),"Guided page "+str(i))
		check(await press("Next" if i<4 else "Finish"),"Guide navigation "+str(i))
	check(panel.tour==-1 and t.civic.get("journal_guide",false),"Guide dismissal is saved")
	for dims in [Vector2i(1440,900),Vector2i(1280,960),Vector2i(1920,1080)]:
		root.size=dims
		await frames()
		var visible=root.get_visible_rect()
		var rect=panel.get_global_rect()
		check(visible.encloses(rect) and rect.position.x<10 and rect.size.x<visible.size.x*.85,"Left panel leaves map visible at "+str(dims))
		for title in panel.TABS:
			if title!="Skills":
				await mouse(panel.sections[panel.group_of(title)].get_global_rect().get_center())
			var tab=panel.tabs[title]
			check(tab.is_visible_in_tree(),"Visible subtab "+title)
			await mouse(tab.get_global_rect().get_center())
			if title=="Skills":
				check(main.story.card.spec.get("founder",false),"Full skill tree")
				await key(KEY_ESCAPE)
				continue
			check(panel.page==title and panel.body.get_child_count()>0 and panel.visible,"Open "+title+" at "+str(dims))
			if panel.body.size.x>panel.scroll.size.x: print("OVERFLOW ",title," ",dims," body ",panel.body.size.x," viewport ",panel.scroll.size.x)
			if title=="Production":
				var content=words()
				check("Grove" in content and "Storage" in content and "pier" in content,"Grove to shipping flow")
				check("Farm to harbor" in content and "Opening inventory" in content and "Closing inventory" in content and ("Day %d"%(t.day+5)) in content,"Six-day stock ledger")
			if title=="Logistics":check("Bahía" in words() and "Round trip" in words(),"Per-partner warehouse details")
	check(t.trade.now()==stamp and paused,"Switching tabs while paused cannot advance time")
	await mouse(panel.sections.Operations.get_global_rect().get_center())
	await mouse(panel.tabs.Logistics.get_global_rect().get_center())
	panel.tabs.Logistics.grab_focus()
	await key(KEY_RIGHT)
	check(root.gui_get_focus_owner()==panel.tabs.Lab,"Arrow keys move focus without opening the tab")
	await key(KEY_ENTER)
	check(panel.page=="Lab","Enter opens focused tab")
	await key(KEY_LEFT)
	await key(KEY_ENTER)
	check(panel.page=="Logistics","Keyboard returns to Logistics")
	var initial_zoom=office.distance
	await mouse(panel.scroll.get_global_rect().get_center(),MOUSE_BUTTON_WHEEL_DOWN)
	check(office.distance==initial_zoom,"No map zoom if short journal is already at bottom")
	await mouse(panel.sections.Commerce.get_global_rect().get_center())
	await mouse(panel.tabs.Fleet.get_global_rect().get_center())
	check(panel.scroll.get_v_scroll_bar().max_value>panel.scroll.size.y,"Long page has a reachable scrollbar")
	await key(KEY_PAGEDOWN)
	check(panel.scroll.scroll_vertical>0,"Page Down scrolls the table")
	await key(KEY_PAGEUP)
	check(panel.scroll.scroll_vertical==0,"Page Up returns to start")
	var zoom=office.distance
	await mouse(panel.scroll.get_global_rect().get_center(),MOUSE_BUTTON_WHEEL_DOWN)
	check(panel.scroll.scroll_vertical>0 and office.distance==zoom,"Mouse wheel scrolls over journal without zooming")
	await mouse(panel.sections.Operations.get_global_rect().get_center())
	await mouse(panel.tabs.Logistics.get_global_rect().get_center())
	var before=t.money
	check(await press("Buy $100") and t.money==before-100 and t.Freight.routes(t).size()==1,"Buy a pack donkey with the journal mouse control")
	if t.Freight.routes(t):
		var id=t.Freight.routes(t).keys()[0]
		var p=t.person("chencho")
		check(body_button(p.name+" •")!=null and "Round trip" in body_button(p.name+" •").explanation and body_button(p.name+" •").change==["driver",id,p.id],"Driver tooltip explains the round trip")
		check(await press(p.name+" •") and t.Freight.routes(t)[id].driver==p.id,"Assign a farmer by clicking the route control")
	await key(KEY_U)
	check(main.story.card.spec.get("founder",false),"Skills keyboard shortcut")
	await key(KEY_U)
	await key(KEY_L)
	check(not panel.visible and paused,"Hide panel while paused")
	await key(KEY_L)
	check(panel.visible and panel.page=="Logistics","Reopening preserves the chosen tab")
	await key(KEY_SPACE)
	check(not paused and Engine.time_scale==1.,"Resume prior speed")
	await key(KEY_F5)
	check(FileAccess.file_exists(main.save_path),"Save from the journal")
	t.money=0
	await key(KEY_F9)
	check(not office.active and not paused and t.money==before-100 and t.Freight.routes(t).size()==1,"Reload restores purchased route and cash")
	await key(KEY_L)
	await frames()
	check(panel.page=="Ledger" and panel.visible,"On-foot shortcut returns to Ledger after reload")

func legacy():
	var save=t.save_state()
	save.version=3
	for k in ["routes","drivers","estates","industrial_version","transactions","hull_receipts"]: save.civic.erase(k)
	save.trade.erase("fleet_version")
	t.load_state(JSON.parse_string(JSON.stringify(save)))
	panel.open("Logistics")
	await frames()
	check("Bahía" in words() and not t.Freight.routes(t),"Legacy partner restored with no free vehicle")
	panel.open("Production")
	await frames()
	check("Storage" in words() and panel.visible,"Legacy town renders current forecast")

func _initialize(): run.call_deferred()
func run():
	main=load("res://scenes/main.tscn").instantiate()
	main.save_path="/tmp/test_industrial_journal_%d.json"%OS.get_process_id()
	root.add_child(main)
	current_scene=main
	for i in 10: await physics_frame
	office=main.management
	panel=office.panel
	t=office.town
	await intro()
	setup_company()
	await journal()
	await legacy()
	if FileAccess.file_exists(main.save_path): DirAccess.remove_absolute(main.save_path)
	print("SUMMARY ",errors," errors")
	quit(errors)
