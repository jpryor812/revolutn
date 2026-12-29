extends "res://tests/test_hq_controls.gd"
## Exercise the restored founder kit through actual HQ input and save/load.
func press_slot(code):
	for down in [true,false]:
		var event=InputEventKey.new()
		event.keycode=code
		event.physical_keycode=code
		event.pressed=down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		for i in 2:await process_frame

func wheel(direction):
	var event=InputEventMouseButton.new()
	event.button_index=direction
	event.pressed=true
	root.push_input(event,true)
	for i in 2:await process_frame

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/hq.tscn").instantiate()
	g.auto_path="user://test-gun-auto.save"
	g.save_path="user://test-gun-manual.save"
	root.add_child(g)
	current_scene=g
	for i in 5:await process_frame
	await click(button(g.ui.pop,"Start in management"))
	await key(KEY_ESCAPE)
	await key(KEY_TAB)
	for i in 2:await process_frame
	var fight=g.combat
	var gun=fight.shooter
	var bar=g.ui.gun_bar
	verify(g.third and bar.is_visible_in_tree() and bar.tiles.size()==3,"Three original quick slots on foot")
	verify(bar.tiles[0].id=="38_revolver" and bar.tiles[0].held and bar.tiles[0].rounds==gun.mag,"Revolver held with loaded count")
	verify(bar.find_children("*","TextureRect",true,false).size()==1,"Original revolver model thumbnail")
	verify(not bar.get_global_rect().intersects(g.ui.stamina.get_global_rect()) and not bar.get_global_rect().intersects(g.ui.footer.get_global_rect()),"Gun tiles clear of vitals and menu")
	verify(g.ui.ammo.text.contains("BANANA REVOLVER") and g.ui.ammo.text.contains("%d  /  %d"%[gun.mag,g.s.ammo-gun.mag]),"Company banana supply is shared")
	var before=g.s.ammo
	gun.fire()
	for i in 2:await process_frame
	verify(g.s.ammo==before-1 and bar.tiles[0].rounds==gun.mag and gun.mag==gun.weapon.magazine-1,"Quick selector follows a real shot")
	await key(KEY_R)
	for i in 2:await process_frame
	verify(g.ui.ammo.text.contains("RELOADING"),"Reload feedback above the quick selector")
	await key(KEY_P)
	await key(KEY_DOWN)
	verify(g.ui.inventory.selected().get("wanted",false) and not button(g.ui.inventory,"TAKE IN HAND"),"Locked weapons show requirements without equip buttons")
	await key(KEY_E)
	await key(KEY_3)
	await key(KEY_P)
	verify(not paused and not fight.has_repeater() and gun.favorites[2]=="","P closes without granting an unowned gun")
	var count=g.s.ammo
	gun.mag=2
	fight.select_gun(true)
	gun.mag=3
	await press_slot(KEY_1)
	verify(not fight.raid.rifle and gun.mag==2,"1 switches to revolver without free reload")
	await press_slot(KEY_3)
	verify(not fight.raid.rifle,"Empty slot leaves current gun alone")
	await press_slot(KEY_2)
	verify(fight.raid.rifle and gun.mag==3,"2 selects repeater and restores magazine")
	await wheel(MOUSE_BUTTON_WHEEL_UP)
	verify(not fight.raid.rifle,"Scroll up selects previous gun")
	await wheel(MOUSE_BUTTON_WHEEL_DOWN)
	verify(fight.raid.rifle,"Scroll down selects next gun")
	await press_slot(KEY_0)
	verify(not fight.raid.rifle,"0 cycles and skips empty slots")
	await press_slot(KEY_9)
	verify(fight.raid.rifle and g.s.ammo==count,"9 cycles backwards, never duplicating bananas")
	await key(KEY_P)
	verify(g.ui.inventory and g.ui.inventory.is_open and paused,"P opens original paused inventory")
	if g.ui.inventory:
		var panel=g.ui.inventory
		verify(panel.rows.size()==2 and panel.rows[0].amount==2,"Inventory knows magazines")
		await key(KEY_3)
		await key(KEY_E)
		verify(not fight.raid.rifle and gun.favorites[2]=="38_revolver","Inventory assigns quick slot and equips revolver")
		await key(KEY_D)
		verify(panel.rows[0].amount==g.s.wood,"Material tab uses estate stock")
		await key(KEY_D)
		verify(panel.rows[0].amount==g.s.ammo,"Ammo tab uses shared supply")
		await key(KEY_D)
		verify(panel.rows[0].amount==g.economy.stock(g.s.econ),"Misc tab uses real crates")
		await key(KEY_ESCAPE)
		verify(not paused and not panel.is_open and not g.paused,"Escape resumes play")
	g.s.metal+=2 # Buy or recover metal before issuing a spare.
	g.open_workbench()
	await process_frame
	verify(not bar.is_visible_in_tree(),"The workbench hides the quick selector")
	await key(KEY_2)
	await key(KEY_G)
	verify(g.workbench.mode=="give","G opens the resident list on an owned weapon")
	await key(KEY_DOWN)
	await key(KEY_DOWN)
	var recipient=g.workbench._crew()[g.workbench.pick]
	var wood=g.s.wood
	await key(KEY_E)
	verify(recipient.get("gun","")=="38_revolver" and g.s.wood==wood-2,"Craft and issue a spare to a civilian")
	await key(KEY_E)
	verify(not recipient.has("gun") and g.s.spares["38_revolver"]==1,"Take back a spare")
	await key(KEY_E)
	verify(recipient.get("gun","")=="38_revolver" and g.s.wood==wood-2,"Reissue a spare without charging twice")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	verify(gun.favorites[1]=="38_revolver" and gun.favorites[2]=="hunting_rifle","Workbench can swap occupied slots")
	fight.raid.mods={"hunting_rifle":["capacity"]}
	await press_slot(KEY_3)
	verify(fight.raid.rifle and gun.weapon.magazine==gun.weapon_stats("hunting_rifle").magazine+2,"Actual shot stats keep installed mods after switching")
	verify(g.save_game(),"Save armed founder")
	fight.select_gun(false)
	gun.set_favorite(0,"38_revolver")
	verify(g.load_game(),"Reload armed founder")
	verify(g.s.people.any(func(p):return p.id==recipient.id and p.get("gun","")=="38_revolver"),"Issued weapon stays with its resident after loading")
	verify(fight.raid.rifle and gun.weapon.id=="hunting_rifle" and gun.favorites==["","38_revolver","hunting_rifle"] and gun.mag==3 and g.s.ammo==count,"Load restores favorite order, magazines, equipped gun and shared ammo")
	fight.raid.erase("loadout")
	fight.restore_guns()
	verify(gun.favorites==["38_revolver","hunting_rifle",""] and gun.weapon.id=="hunting_rifle","Legacy rifle save restores both slots")
	print("SUMMARY ",failures," errors")
	quit(failures)
