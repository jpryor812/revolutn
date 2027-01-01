extends SceneTree
var errors=0
var main
var t
var game
var panel

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	load("res://scripts/fx/sfx.gd").muted=true
	play.call_deferred()

func click(words):
	for b in panel.body.find_children("*","Button",true,false):
		if b.text.begins_with(words) and not b.disabled:
			b.pressed.emit()
			return true
	return false

func construct(mode,key):
	mode.target={"slot":"furniture","key":key,"reason":"","transform":mode.piece_transform(mode.current_def(),"furniture",key,mode.rotation_steps)}
	mode.live_menu.commit()
	if mode.enabled: mode.set_enabled(false)

func interact(key,at):
	main.survivor.global_position=main.town_world._on_ground(at)+Vector3.UP*.1
	var target=main.interactions.best()
	check(target.get("key","")==key,"E reaches "+key+" (got "+target.get("key","none")+")")
	if target.get("key","")!=key: return
	main.interactions.target=target
	main.interactions.use()

func check_third_person(stage):
	var player=main.survivor
	check(player.player_camera.current and not player.first_person and player.body_pivot.visible and player.spring.spring_length>0.0,"Third person "+stage)

func play():
	main=load("res://scenes/standalone.tscn").instantiate()
	main.save_path="user://opening_test.json"
	root.add_child(main)
	current_scene=main
	for i in 8: await physics_frame
	main._enter_settlement()
	game=main.estate
	t=game.t
	panel=main.management.panel
	var story=main.story
	var card=story.card
	var raid=main.town_world.raid
	for i in 6: await physics_frame
	check(game.planning() and t.money==1000 and not t.plot_owned and not main.management.active,"On foot before purchase")
	check_third_person("before buying the village")
	main.survivor.first_person=true
	game.restored()
	check_third_person("after restoring the introduction")
	check(main.campaign.community.levels()[3][1]==0,"No defense before hiring guards")
	check(t.Shops.lock_reason("stand",2,1)=="" and t.Shops.lock_reason("stand",1,1)!="" and t.Shops.lock_reason("stand",2,0)!="","Banana stand at level two with Builder I")
	interact("elder",game.Opening.VL.ELDER)
	check(card.pick(0) and t.plot_owned and t.money==900,"Buy the village from Doña Remedios")
	for id in ["lupe","beto"]:
		interact("talk_"+id,t.person(id).pos)
		check(card.pick(0) and t.person(id).job=="guard","Hire "+id)
	check(t.with_job("guard").size()==2 and game.Opening.step(game)[0]=="Bench","Workbench follows the guards")
	interact("bench",game.Opening.VL.WORKBENCH)
	var primary=story.bench.primary()
	check(card.is_open and primary.off=="" and primary.text=="Make yours","The workbench offers the revolver kit")
	primary.do.call()
	for i in 4: await physics_frame
	check(raid.active and game.state.order==6,"Six collectors")
	check_third_person("during the opening defense")
	for i in 360:
		if not raid.active: break
		for row in raid.soldiers.duplicate():
			if is_instance_valid(row.who) and row.who.is_alive(): row.who.take_damage(10000.)
		await physics_frame
	check(game.cleared() and game.clock.day==1 and game.Opening.step(game)[0]=="Dock","Post-defense dock arrival and time to loot")
	check(t.civic.drops.size()>0 and t.civic.drops.all(func(b):return not b.has("orders") and not b.has("next_attack")),"Loot never reveals the next attack")
	if t.civic.drops:
		var bag=t.civic.drops[0]
		var before_loot=t.money
		main.campaign.collect(bag)
		check(t.money==before_loot+bag.money and not card.is_open and game.clock.day==1,"Loot usable before the business closes")
	interact("talk_"+game.state.arrivals[0],t.person(game.state.arrivals[0]).pos)
	check(card.pick(0) and game.Opening.step(game)[0]=="House","Receive supplies")
	var mode=main.build_mode
	# Speak to both arrivals before placing a home, including the second
	# resident immediately after the first hands over the supplies.
	var wood=t.stock.count("wood")
	var first=game.state.arrivals[0]
	var second=game.state.arrivals[1]
	interact("talk_"+second,t.person(second).pos)
	check(card.is_open and paused and not card.choose("Hire scout"),"No premature hiring prompt")
	check(card.choose("I'll come back") and not card.is_open and not paused and not mode.enabled,"Leave before building")
	interact("talk_"+first,t.person(first).pos)
	var key=InputEventKey.new()
	key.pressed=true
	key.physical_keycode=KEY_ESCAPE
	card._opened_ms-=200
	card._input(key)
	check(not card.is_open and not paused and not mode.enabled,"Escape returns control at the dock")
	interact("talk_"+first,t.person(first).pos)
	key.physical_keycode=KEY_B
	card._input(key)
	check(not card.is_open and not paused and mode.enabled and mode.current_def().id=="cottage","B goes straight to cottage placement")
	mode.set_enabled(false)
	game.next_task()
	check(mode.enabled and mode.pieces[mode.selected].id=="cottage","First building is the cottage")
	mode.set_enabled(false)
	interact("talk_"+second,t.person(second).pos)
	check(card.choose("Build a cottage") and not card.is_open and not paused and mode.enabled and mode.current_def().id=="cottage","Build from the second scout's dialogue after cancelling")
	check(t.stock.count("wood")==wood and not t.person(first).hired and not t.person(second).hired,"No repeat supplies, build charge or early hire")
	construct(mode,Vector3i(8,-18,0))
	for id in game.state.arrivals:
		interact("talk_"+id,t.person(id).pos)
		check(card.choose("Hire scout") and t.person(id).job=="scout" and not paused,"Hire dock scout after building")
	check(t.with_job("scout").size()==2 and game.Opening.step(game)[0]=="Plant","Initial searches")
	var shortcut=InputEventKey.new()
	shortcut.physical_keycode=KEY_B
	shortcut.pressed=true
	main._unhandled_input(shortcut)
	var field=main.management.field
	check(field.visible and field.sections()[field.category]=="Production","Guided planting")
	for i in 2: field.navigate(KEY_ENTER)
	check(t.plants().size()==16 and t.mature_count()==14 and t.daily_potential()==60,"Two seedlings bloom tomorrow")
	game.next_task()
	check(mode.enabled and mode.pieces[mode.selected].id=="warehouse","Guided warehouse placement on foot")
	construct(mode,Vector3i(-3,-15,0))
	game.next_task()
	check(field.visible and field.choices[field.index].key=="small","Guided cart purchase")
	check_third_person("before buying the cart")
	if DisplayServer.get_name()=="headless":
		field.navigate(KEY_ENTER)
	else:
		var mouse=InputEventMouseButton.new()
		mouse.button_index=MOUSE_BUTTON_LEFT
		mouse.pressed=true
		root.push_input(mouse,true)
		mouse.pressed=false
		root.push_input(mouse,true)
	check(t.Freight.home_cart(t),"Buy an illustrated cart")
	check_third_person("after buying the cart")
	game.next_task()
	check(panel.page=="Shipping" and click("Sign and load"),"Sign an order")
	var before=panel.revision
	check(t.buy_into_storage(),"Buy a crate while planning")
	for i in 3: await process_frame
	check(panel.revision>before and t.trade.project(7).daily[1].opening==41,"Contract refresh without reprioritizing")
	panel.open("Hiring")
	var p=t.person(game.state.arrivals[0])
	check(click(p.name) and game.search(p).kind=="Village","Switch search via name")
	check(click(p.name) and game.search(p).kind=="Specialist","Restore specialist search")
	t.firms[1].wood=10
	panel.meet_firm(1)
	var table=card._screen
	check(is_instance_valid(table) and table.lists.size()==2,"Full-screen trade meeting")
	if is_instance_valid(table):
		table.change(1,"cash",5)
		table.change(0,"wood",1)
		var cash=t.money
		table.submit()
		check(t.money==cash-5 and t.firms[1].wood==9,"Complete a live company trade")
		table.show_info("Espionage")
		table.show_info("Agreements")
		table.show_info("Trade")
		table.survey()
		table.leave()
	panel.open("Shipping")
	var open=t.trade.offers.size()
	for i in 14:
		game.next_task()
		if card.is_open and card.spec.get("founder",false):
			card.close()
			continue
		if card.is_open: break
	check(open>0 and t.trade.offers.size()==open and card.is_open and card.spec.title=="End Day","T reaches End Day without declining remaining offers")
	if card.is_open: card.pick(0)
	for i in 2: await process_frame
	check(t.day==2 and t.crates_grown()==60 and t.mature_count()==16,"Manual transition, single harvest and bloom")
	check(not main.updates.visible and not main.hud.visible,"Legacy sidebar hidden during report")
	var report_labels=card._root.find_children("*","Label",true,false).map(func(l):return l.text)
	check(card.spec.get("plain",false) and "First successful defense" in report_labels and "16 banana trees planted" in report_labels,"Closing report names both achievements")
	check(card.is_open and card.pick(0) and card.spec.title=="Morning edition","Daily report followed by Gazette")
	check(card.spec.get("plain",false) and card.spec.get("paper","")=="newsprint","Newspaper replaces the company form")
	card.close()
	for i in 5: await physics_frame
	check(main.updates.todo and main.updates.visible and main.hud.visible and not main.management.active and not main.survivor.first_person,"Third-person morning")
	print("OPENING FAILURES ",errors)
	quit(errors)
