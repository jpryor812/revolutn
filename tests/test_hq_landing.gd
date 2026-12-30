extends "res://tests/test_hq_controls.gd"

func snap(label):
	if DisplayServer.get_name()=="headless":return
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://hq-"+label+".png")

func walk_to(pt):
	for i in 1200:
		var delta=pt-g.combat.planar(g.combat.player.position)
		if delta.length()<.35:break
		g.combat.move_dir=Vector3(delta.x,0,delta.y).normalized()
		g.combat.step_hero(.033)
	g.combat.move_dir=Vector3.ZERO
	g.combat.motion.reset()
	g.landing.frame(.033)
	verify(g.combat.planar(g.combat.player.position).distance_to(pt)<1.,"Walk to "+str(pt))

func place_post():
	for down in [true,false]:
		var event=InputEventMouseButton.new()
		event.position=root.get_visible_rect().size*.5
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		root.push_input(event,true)
	for i in 3:await process_frame

func job_cell(person,role):
	for b in g.ui.body.find_children("*","Button",true,false):
		if b.get_meta("person",-1)==person and b.get_meta("job","")==role:return b
	return null

func run():
	seed(140)
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/hq.tscn").instantiate()
	g.auto_path="user://test-ferry-auto.save"
	g.save_path="user://test-ferry-manual.save"
	root.add_child(g)
	current_scene=g
	for i in 5:await process_frame
	await snap("Welcome")
	await click(button(g.ui.pop,"Land at"))
	var pier=g.landing
	var hero=g.combat.player
	verify(g.combat.office_pos()==Vector2(0,9) and pier.berth==Vector2(0,70),"Office nine metres closer to the original pier")
	verify(g.third and pier.stage=="landing" and g.population()==10,"New founder starts aboard in third person")
	verify(g.s.metal==0 and g.s.vehicles.is_empty(),"Wood, stone, no metal or vehicle before charter")
	verify(pier.guests.size()==1 and pier.guests[0].person.name=="Doña Remedios" and pier.guests[0].global_position.z<30.,"Only Remedios waits inland")
	verify(g.land.bodies.values().all(func(resident):return resident.body.position.z<60. and resident.start.y<60. and (resident.start+resident.path).y<60.),"No workers walking the pier during landing")
	verify(not g.economy.staged(g.s.econ) and not g.economy.stock(g.s.econ),"No cargo waiting for pickup")
	await snap("Approach")
	verify(not g.ui.minimap.visible,"No stale land map while approaching by boat")
	pier.frame(4.5)
	verify(pier.stage=="hale" and g.combat.can_walk(g.combat.planar(hero.position)),"Safe landing")
	verify(not pier.guests.front().armed and not pier.guests.front().rig.gun,"Remedios greets the founder with empty hands")
	await snap("Pier")
	verify("Office plaza" in pier.marker.text and "WASD" in pier.hint(),"Pier directs the player inland before naming a target")
	verify(g.s.food==6 and g.s.water==6 and g.town.defense<g.population() and g.s.happy<g.need() and g.town.shortages.size()==4,"Food, water, defense and happiness all need attention on arrival")
	await key(KEY_E)
	verify(not g.ui.pop.visible,"Remedios is not on the dock")
	await key(KEY_L)
	verify(g.page=="Ledger" and not g.third,"L opens the ledger on arrival")
	await key(KEY_ESCAPE)
	verify(g.third and not g.page,"Esc returns to the pier")
	g.combat.move_dir=Vector3.FORWARD
	for step in 650:
		g.combat.step_hero(1./30.)
		if pier.nearby():break
	g.combat.move_dir=Vector3.ZERO
	verify(pier.nearby() and hero.position.z<28.,"Walk from landing through the village to Doña Remedios")
	await key(KEY_E)
	verify(not g.sites("farm") and not g.economy.road.storage and not hero.armed,"No farm, storage or revolver on arrival")
	await snap("Charter")
	await click(button(g.ui.pop,"Buy the village"))
	verify(g.s.charter and g.page=="Build" and g.s.cash==7000,"Matriarch sells the land and opens Build")
	await snap("Plantation")
	verify("grace period" in g.town.condition_line(),"No premature worker departure countdown")
	await click(button(g.ui.body,"Choose site"))
	var before_zoom=g.zoom
	await scroll_belt(MOUSE_BUTTON_WHEEL_UP)
	verify(g.zoom<before_zoom and g.build.selected=="farm","Zoom into a placement during the guided opening")
	await key(KEY_MINUS)
	verify(is_equal_approx(g.zoom,before_zoom),"Keyboard zoom out while building")
	verify(not g.build.commit(g.build.path(Vector2.ZERO)) and g.s.cash==7000,"No charge for invalid planting")
	var pt=Vector2(-55,18)
	var pixel=g.camera.unproject_position(g.land.ground(pt))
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
	await process_frame
	verify(g.sites("farm").size()==4 and g.economy.insights.trees==40 and g.s.cash==6560,"One field placement plants 40 productive trees")
	await snap("Grove")
	verify(g.ui.flash_time<=0.,"Old placement error clears on planting")
	verify(g.page=="Build" and not g.third and g.ui.lesson_panel.visible,"Planting keeps Build open with warehouse instructions over the map")
	verify(g.ui.lesson_body.find_children("*","Label",true,false).any(func(l):return "250 crates" in l.text and "stop picking" in l.text),"Explain why storage is essential")
	verify(pier.stage=="small_warehouse" and g.page=="Build" and not pier.guests,"Storage must be built before the ferry")
	verify(g.save_game() and g.load_game() and pier.stage=="small_warehouse","Resume between grove and warehouse")
	for i in 3:await process_frame
	await click(button(g.ui.body,"Build at"))
	verify(g.sites("small_warehouse").size()==1 and g.economy.road.storage==250 and g.s.cash==6310,"Starter warehouse adds 250 crates of capacity")
	var small=g.sites("small_warehouse")[0]
	verify(g.Catalog.size_of(small)==Vector2(4,4),"Small warehouse uses a quarter of its previous footprint")
	var shelves=g.land.structures[small.id].node.get_node("Inventory")
	var timer=g.land.structures[g.sites("farm")[0].id].node.get_node("Bloom")
	g.economy.update_stores()
	verify(not g.economy.stock(g.s.econ) and not shelves.get_child(0).visible,"No decorative stock in the new warehouse")
	verify("Harvest" in timer.text,"Bloom timer tied to production")
	g.economy.add_crates(1)
	g.economy.update_stores()
	verify(shelves.get_child(0).visible,"Only real inventory appears")
	g.economy.consume_crates(1)
	g.economy.update_stores()
	verify(not shelves.get_child(0).visible,"Emptying storage removes the visible stock")
	await snap("SmallStore")
	await click(button(g.ui.pop,"Walk to"))
	verify(g.third and not hero.armed and g.s.metal==2 and not pier.guests,"Remedios supplies the two pieces of metal for a revolver")
	var bloom=timer.text
	g.step(.5)
	g.economy.update_stores()
	verify(timer.text==bloom,"Harvest week holds before the first raid")
	walk_to(pier.desk()+Vector2(0,3))
	await snap("Bench")
	await key(KEY_E)
	verify(g.workbench and g.workbench._model and g.frozen(),"E at the physical workbench previews the revolver")
	for i in 12:await process_frame
	verify(not hero.is_visible_in_tree() and g.workbench._camera.current,"Camera cannot restore the founder over the bench")
	await snap("Workbench")
	await key(KEY_ESCAPE)
	verify(not g.workbench and g.camera.current and g.ui.visible and not hero.armed,"Leave restores founder view without crafting")
	await key(KEY_E)
	await click(button(g.workbench,"E   Craft"))
	verify(hero.armed and g.s.crafted and g.s.wood==74 and g.s.metal==0,"Bench consumes materials to equip revolver")
	verify(g.save_game() and g.load_game() and not g.page and hero.armed and pier.stage=="road","Save keeps the road objective and gun")
	for i in 3:await process_frame
	walk_to(Vector2(-8,17))
	await snap("Arrows")
	walk_to(Vector2(-8,2))
	walk_to(Vector2(0,-6))
	walk_to(Vector2(3,-9))
	verify(g.third and pier.stage=="barricade" and pier.route.arrows.size()>20,"Walk along animated arrows to build on foot")
	await key(KEY_B)
	verify(g.third and g.build.belt.visible,"B opens the construction belt in third person")
	await key(KEY_RIGHT)
	await key(KEY_DOWN)
	verify(g.build.belt.kinds==["barricade"] and g.build.belt.choosing,"Opening belt only offers the barricade")
	await snap("Barricades")
	await scroll_belt(MOUSE_BUTTON_WHEEL_DOWN)
	verify(g.build.belt.visible and g.build.belt.kinds==["barricade"] and not g.build.selected,"Tutorial blocks other plans before selection")
	await key(KEY_ENTER)
	await key(KEY_UP)
	await scroll_belt(MOUSE_BUTTON_WHEEL_LEFT)
	verify(g.build.selected=="barricade" and g.build.preview.visible,"Tutorial locks the selected hologram until placed")
	await snap("Place")
	var initial_defense=g.town.defense
	await place_post()
	verify(g.sites("barricade").size()==1 and pier.opening and g.third,"First barricade placed individually on foot")
	await place_post()
	verify(g.sites("barricade").size()==2 and pier.stage=="volunteers" and not g.s.defense.warned,"Second barricade summons volunteers, not soldiers")
	hero.position=g.land.ground(Vector2(13,-9))
	verify(g.save_game() and g.load_game() and pier.stage=="volunteers","Resume the approach from the edge of the build area")
	for i in 150:
		pier.frame(.1)
		if g.ui.pop.visible:break
	verify(g.ui.pop.visible and pier.stage=="volunteers","Both unarmed residents walk to the barricades before asking for help")
	await snap("Volunteers")
	await click(button(g.ui.pop,"Take the metal"))
	verify(g.s.metal==4 and pier.stage=="guard_workshop","The volunteers bring enough metal for both revolvers")
	walk_to(Vector2(0,-6))
	walk_to(Vector2(-8,2))
	walk_to(Vector2(-8,17))
	walk_to(pier.desk()+Vector2(0,3))
	await key(KEY_E)
	verify(g.workbench and not g.workbench.primary().off,"The bench can make spares while the founder keeps the pistol")
	await key(KEY_M)
	verify(g.workbench.mode=="guns","Mods cannot spend the guards’ metal")
	await snap("GuardWorkbench")
	await key(KEY_E)
	verify(g.workbench and pier.drill.count()==1 and g.s.metal==2,"The first spare is stored")
	await key(KEY_ESCAPE)
	verify(g.save_game() and g.load_game() and pier.drill.count()==1 and pier.stage=="guard_workshop","Resume between two revolvers")
	await key(KEY_E)
	await key(KEY_E)
	verify(not g.workbench and pier.drill.count()==2 and g.s.metal==0 and g.s.wood==64 and hero.armed and pier.stage=="guard_posts","Two spares cost four wood and four metal")
	walk_to(Vector2(-8,17))
	walk_to(Vector2(-8,2))
	walk_to(Vector2(0,-6))
	walk_to(Vector2(5,-9))
	for i in 2:
		await key(KEY_E)
		var card=pier.drill.card
		verify(card.is_open and not card.choose("Dock"),"Guard conversation blocks the dock")
		await snap("GuardOrders"+str(i))
		verify(pier.drill.instructions.is_visible_in_tree() and pier.drill.instructions.global_position.x>=card._frame.get_global_rect().end.x,"Guard help stays to the right of orders")
		verify(card.choose("Banana Revolver") and card.choose("Front path"),"Hand over a revolver and give front path orders")
		card.close()
		await process_frame
		if not i:
			verify(pier.drill.remaining().size()==1 and not g.s.defense.warned,"First guard waits for the second")
			verify(g.save_game() and g.load_game() and pier.drill.remaining().size()==1 and pier.drill.count()==1,"Reload restores the first guard’s post and spare count")
	verify(pier.stage=="watch" and not pier.drill.count() and not pier.drill.remaining(),"Both armed guards unlock the first warning")
	verify(g.ui.pop.visible and g.s.defense.warned and g.s.defense.due==g.now()+1.,"One-hour countdown after preparation")
	verify(g.town.defense==initial_defense+2,"Both barricades count before the patrol")
	await snap("FirstWarning")
	await click(button(g.ui.pop,"Stay on watch"))
	await key(KEY_B)
	verify(not g.page and g.third,"Shipments and demolition wait for the defense")
	await key(KEY_P)
	verify(g.ui.inventory.is_open,"Inventory remains available on watch")
	await key(KEY_ESCAPE)
	verify(not g.ui.inventory.is_open,"Return to the barricades")
	verify(g.save_game() and g.load_game() and not g.paused and g.third,"Resume at the north road without losing preparation time")
	for i in 3:await process_frame
	g.combat.join_patrol()
	verify(not pier.guests and not pier.boat,"Saving before first patrol never summons the ferry early")
	verify(g.battle and g.third and not g.frozen() and g.combat.remaining()==6 and hero.position.z<0,"Muster at the north road with six attackers")
	verify(g.combat.friends.filter(func(a):return a.armed).size()==2 and "Aim" in g.combat.context_hint(),"Two starting guards and live tutorial hints")
	for a in g.combat.friends:
		if a.armed:verify(pier.drill.ready(a.person) and a.position.z< -10 and a.rig.gun,"Guard starts the raid on the front path with the issued weapon")
	await snap("FirstDefense")
	var aim_button=InputEventMouseButton.new()
	aim_button.button_index=MOUSE_BUTTON_RIGHT
	aim_button.pressed=true
	Input.parse_input_event(aim_button)
	for i in 12:await process_frame
	verify(g.combat.shooter.aiming and g.camera.fov<58.,"Right mouse raises the newly crafted pistol in the first defense")
	await snap("Aim")
	aim_button=aim_button.duplicate()
	aim_button.pressed=false
	Input.parse_input_event(aim_button)
	await process_frame
	g.combat.hp=45
	verify("H   Eat" in g.combat.context_hint(),"Low health replaces aiming guidance")
	await key(KEY_H)
	verify(g.combat.hp==55,"H heals in the opening fight")
	g.combat.hp=100
	await defend_patrol()
	verify(not g.battle and g.s.wins==1 and g.s.kills==6 and g.s.defense.raids==1,"First defense counts once")
	verify(not g.s.defense.warned and g.s.defense["size"]==20 and g.s.defense.due-g.now() in [96.,120.,144.],"Second collection is 20 troops with a hidden 4–6 week delay")
	verify(g.third and pier.stage=="investigate" and not g.ui.pop.visible,"Patrol leaves a physical letter")
	verify(g.write_save("user://orders.save") and g.load_game("user://orders.save") and pier.stage=="investigate","The fallen dispatch survives a save")
	hero.position=g.land.ground(g.s.defense.dispatch)
	await key(KEY_E)
	verify(pier.orders_page and pier.orders_page.lines.size()>2,"E opens the original field orders")
	await snap("Letter")
	await click(button(g.ui.pop,"Get ready"))
	verify(pier.stage=="pledge" and g.third and not g.s.passengers.is_empty(),"Return to the matriarch before the ferry")
	hero.position=g.land.ground(g.combat.office_pos()+pier.PLAZA+Vector2(0,2))
	await key(KEY_E)
	await click(button(g.ui.pop,"I’ll meet"))
	verify(pier.stage=="incoming" and pier.guests.size()==2 and hero.position.z<30.,"Two passengers arrive while founder remains in the village")
	pier.frame(2.2)
	verify(pier.guests.all(func(a):return a.global_position.distance_to(pier.boat.global_position)<2.3),"Passengers ride on the moving boat")
	pier.frame(4.)
	walk_to(Vector2(0,25))
	walk_to(Vector2(0,87))
	await snap("Arrivals")
	await key(KEY_E)
	await click(button(g.ui.pop,"Welcome both"))
	verify(g.ui.sidebar.size.x<=root.get_visible_rect().size.x*.505 and not g.third,"Half screen hiring over the estate")
	verify(g.page=="Hiring" and g.population()==12 and not g.s.passengers and not g.workers("idle"),"Both passengers join in one conversation and jobs are filled")
	verify(not g.ui.sidebar.navigation.visible and not g.ui.sidebar.links.visible,"Opening keeps both tiers of navigation closed")
	verify(g.ui.body.find_children("*","Button",true,false).filter(func(b):return b.has_meta("person")).size()==84 and not button(g.ui.body,"Confirm jobs"),"All 84 jobs shown before confirmation")
	verify(not g.ui.body.find_children("*","Label",true,false).any(func(l):return "★ Bruno" in l.text or "★ Emilio" in l.text),"New arrivals are not marked as specialists")
	await snap("CrewPreview")
	for idx in range(1,6):
		var target=24 if idx==5 else 12
		verify(g.ui.needs[idx][1].text.ends_with("/%d"%target),"Header shows the target for "+g.ui.needs[idx][0])
	g.ui.sidebar.confirm_jobs(true)
	verify(pier.stage=="hiring","Cannot bypass job lessons")
	await snap("JobLesson")
	for i in 7:
		verify(g.s.get("job_lesson",-1)==i,"Review job "+str(i+1))
		var next=button(g.ui.lesson_body,"Next")
		if next:
			g.ui.lesson_scroll.ensure_control_visible(next)
			for j in 2:await process_frame
		await click(next)
		if i==2:
			verify(g.write_save("user://lesson.save") and g.load_game("user://lesson.save") and g.s.job_lesson==3 and g.page=="Hiring","Resume mid-lesson on the correct job")
			for j in 4:await process_frame
	verify(g.s.job_lesson==7 and button(g.ui.body,"Confirm jobs"),"Only seven lessons unlock confirmation")
	var arrival=g.workers("farmer").filter(func(p):return p.id in g.s.arrivals).front()
	var estimate=g.ui.sidebar.move_effect(arrival,"guard")
	verify(estimate.picking>=g.economy.insights.crop and estimate.defense>g.town.defense,"Suggestion covers the crop and improves defense")
	await click(button(g.ui.lesson_body,"Optional"))
	var plan=g.ui.sidebar.plan
	var proposed=plan.people(g)
	verify(arrival.role=="farmer" and plan.projected(arrival).role=="guard" and estimate.defense==g.ui.sidebar.projected_defense(proposed) and estimate.pay==plan.wages(proposed),"Suggested move previews changes without affecting the roster")
	var cell=job_cell(arrival.id,"guard")
	verify(cell.text.contains("✓") and cell.focus_mode==Control.FOCUS_ALL,"Assigned cell has a check and accepts keyboard focus")
	await click(cell)
	verify(plan.projected(arrival).role=="idle" and button(g.ui.body,"Confirm jobs").disabled and button(g.ui.body,"Confirm and go").disabled,"Unassigned worker blocks both confirmation paths")
	g.ui.sidebar.confirm_jobs(true)
	verify(pier.stage=="hiring","Shortcut cannot bypass an unassigned worker")
	await click(job_cell(arrival.id,"farmer"))
	verify(not button(g.ui.body,"Confirm jobs").disabled,"Reassignment restores confirmation")
	var original=g.s.duplicate(true)
	var farmer=g.s.people[0]
	var preview=g.ui.sidebar.estate_preview([farmer,"salesperson"])
	verify(preview.rows[0][2]<preview.rows[0][1] and preview.rows[1][2]!=preview.rows[1][1] and g.s==original,"Hover compares both roles without changing the roster")
	await snap("Jobs")
	var jobs=g.ui.body.find_children("*","Button",true,false).filter(func(b):return b.has_meta("person"))
	verify(jobs.size()==12*7,"All twelve residents and seven professions")
	verify(g.write_save("user://assigned.save"),"Save final assignment review")
	await click(button(g.ui.body,"Confirm and go"))
	verify(g.third and pier.near_bench(),"Optional shortcut lands in reach of the shipping desk")
	verify(g.load_game("user://assigned.save"),"Restore final review for the walk")
	for i in 3:await process_frame
	await click(button(g.ui.body,"Confirm jobs"))
	verify(pier.stage=="office" and g.third and hero.position.z>80.,"Confirm jobs returns to dock on foot")
	walk_to(pier.desk()+Vector2(0,3))
	await key(KEY_E)
	verify(g.page=="Shipping" and not g.third and not pier.opening,"E opens Shipping only at the office")
	verify(g.frozen(),"First contract lesson waits for the reader")
	await snap("Shipping")
	verify(g.s.stone==6 and g.s.trade_intro=="shipping" and button(g.ui.lesson_body,"Build more trees")!=null,"The guided sale opens on grove expansion with six stone left")
	verify(g.sites("farm").size()==4 and g.economy.insights.crop==160 and g.economy.insights.pack==240,"Two ten-tree blocks fill the packing gap")
	verify(not button(g.ui.body,"Sign") or button(g.ui.body,"Sign").disabled,"No signing before expanding")
	await key(KEY_ESCAPE)
	if not g.third:await key(KEY_TAB)
	verify(not g.frozen(),"Leaving first sale resumes play")
	hero.position=g.land.ground(pier.desk()+Vector2(0,2))
	g.s.metal+=10
	var interact=InputEventKey.new()
	interact.physical_keycode=KEY_E
	interact.pressed=true
	root.push_input(interact,true)
	interact.pressed=false
	root.push_input(interact,true)
	await process_frame
	verify(g.workbench and g.workbench._model,"Workshop remains usable after the defense")
	await key(KEY_M)
	var before=g.s.metal
	var delay=g.combat.shooter.weapon.reload
	await key(KEY_E)
	await key(KEY_E)
	verify(g.s.metal==before-2 and is_equal_approx(g.combat.shooter.weapon.reload,delay*.8),"Spring changes reload and cannot be purchased twice")
	await key(KEY_ESCAPE)
	await key(KEY_DOWN)
	await key(KEY_F)
	verify(not g.combat.has_repeater(),"Purchases require an armory")
	g.place("armory",Vector2(55,10))
	var cash=g.s.cash
	g.s.cash=999
	await key(KEY_F)
	verify(not g.combat.has_repeater() and g.s.cash==999,"Repeater purchase requires the full $1000")
	g.s.cash=cash
	await key(KEY_F)
	verify(g.combat.raid.rifle and g.s.cash==cash-1000,"Buy and equip the repeater")
	await key(KEY_M)
	var original_size=g.combat.shooter.weapon.magazine
	await key(KEY_DOWN)
	await key(KEY_E)
	verify(g.combat.shooter.weapon.magazine==original_size+2,"Extended feed increases the repeater magazine")
	await key(KEY_ESCAPE)
	await key(KEY_UP)
	await key(KEY_E)
	verify(not g.combat.raid.rifle and g.combat.has_repeater(),"Changing back keeps the purchased gun")
	await key(KEY_ESCAPE)
	var gun_save="user://bench-roundtrip.save"
	verify(g.write_save(gun_save) and g.load_game(gun_save) and g.combat.has_repeater() and is_equal_approx(g.combat.shooter.weapon.reload,delay*.8),"Equipment persists across save and load")
	if not g.third:await key(KEY_TAB)
	await process_frame
	var officer=g.workers("guard").front()
	hero.position=g.land.bodies[officer.id].body.position
	await key(KEY_E)
	verify(pier.drill.card.is_open and pier.drill.card.choose("Dock"),"Guard orders allow dock duty after orientation")
	pier.drill.card.close()
	await process_frame
	verify(officer.watch=="dock" and g.land.bodies[officer.id].body.position.z>70,"Guard reaches the assigned watch")
	hero.position=g.land.ground(Vector2(0,89))
	await key(KEY_E)
	verify(g.page=="Build" and g.build.materials,"Hale sells supplies from the end of the pier")
	await key(KEY_ESCAPE)
	await key(KEY_TAB)
	verify(not g.third,"Builder view available")
	g.race.arrive()
	for i in 3:await process_frame
	await click(button(g.ui.pop,"Meet at"))
	pier.frame(6.2)
	verify(g.third and pier.stage=="meet" and g.population()==12,"Radio applicants also wait at the dock")
	hero.position=pier.position+Vector3(0,.95,18.)
	await key(KEY_E)
	await click(button(g.ui.pop,"Decline"))
	verify(g.population()==12 and not pier.stage,"Declining an applicant costs no bed")
	g.race.arrive()
	for i in 3:await process_frame
	await click(button(g.ui.pop,"Meet at"))
	pier.frame(6.2)
	hero.position=pier.position+Vector3(0,.95,18.)
	await key(KEY_E)
	await click(button(g.ui.pop,"Welcome aboard"))
	verify(g.population()==13 and g.page=="Hiring" and g.s.people.back().role=="idle","Later arrivals also open all-resident Hiring")
	await key(KEY_ESCAPE)
	verify(g.load_game("user://orders.save"),"Return to the first victory")
	g.s.defense.due=g.now()+.5
	g.step(.25)
	verify(not g.battle,"Can finish preparing until the deadline")
	g.step(.25)
	verify(g.battle and g.combat.remaining()==20,"Second collection actually fields the announced 20 soldiers")
	g.combat.resolve(true)
	verify(pier.stage=="investigate" and g.third and not g.s.defense.has("orders"),"Waiting at the first dispatch resumes investigation after a second raid")
	# Revisit the planning save and let the patrol reach town on the clock.
	verify(g.load_game() and g.s.defense.get("tutorial",false),"Preparation save still has the first patrol")
	g.step(.5)
	verify(not g.battle and g.s.defense.warned,"No early attack during preparation")
	g.step(.5)
	verify(g.battle and g.combat.remaining()==6,"Patrol arrives at the one-hour deadline")
	g.combat.resolve(false)
	verify(not g.s.defense.has("tutorial") and not g.s.wins and button(g.ui.pop,"Try the defense")!=null,"A lost defense offers a retry without a false victory")
	for kind in ["well","coop","church","tower"]:
		g.place(kind,Vector2(80.,float(g.s.next_id)*3.))
	g.land.refresh()
	g.town.stats()
	var road_defense=g.town.defense
	verify(road_defense==initial_defense+2+2,"Two barricades and an unstaffed watchtower")
	g.workers("guard").front().watch="" # Test post staffing outside the forced tutorial orders.
	g.town.stats()
	verify(g.town.defense==road_defense and g.combat.warning_hours()==2,"Lookout gives warning without counting the guard twice")
	for i in 4:g.place("barricade",Vector2(82,3*i))
	g.town.stats()
	verify(g.s.food==20 and g.s.water==20 and g.s.happy>=g.need() and g.town.defense>=g.population(),"Working village improvements resolve the founding deficits")
	print("SUMMARY ",failures," errors")
	quit(1 if failures else 0)
