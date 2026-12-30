extends "res://tests/test_hq_live_input.gd"

func shows(words):
	for item in g.ui.body.find_children("*","Label",true,false):
		if item.text.contains(words):return true
	return false

func visible_action(prefix):
	var action=button(g.ui.body,prefix)
	return action and g.ui.scroll.get_global_rect().encloses(action.get_global_rect())

func select_plot(point):
	# A click can arrive without a preceding mouse motion at that point.
	var screen=g.camera.unproject_position(g.land.ground(point))
	for down in [true,false]:
		var event=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		event.position=screen
		root.push_input(event,true)
	await frames(3)

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	g.auto_path="user://test-inspection-auto.save"
	root.add_child(g)
	current_scene=g
	await frames(4)
	var sim=g.economy
	var store=g.sites("warehouse").front()
	var dock=g.sites("dock").front()
	var stable=g.sites("stable").front()
	var grove=g.sites("farm").front()
	g.paused=true
	sim.add_crates(17)
	await select_plot(g.pos(store))
	verify(g.page=="Inspect" and g.build.pin==store.id and shows("Medium warehouse") and shows("100%") and shows("17 / 500 crates"),"A paused map click inspects the actual store and its stock")
	verify(g.build.outline.visible and g.build.corners.size()==4 and not g.build.selected,"Selection highlights the lot without starting placement")
	var ammo=g.s.ammo
	await click(button(g.ui.body,"Open 1 crate"))
	verify(sim.stored(sim.e)==16 and g.s.ammo==ammo+30,"A warehouse crate provides 30 bananas for ammunition and healing")
	sim.add_crates(484)
	g.ui.refresh()
	verify(shows("Storage full") and shows("500 / 500 crates"),"Full warehouse reports its blocker")
	if DisplayServer.get_name()!="headless":
		await frames(4)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://dispatch-Inspection.png")
	verify(button(g.ui.body,"Find buyers") and button(g.ui.body,"Sell surplus") and button(g.ui.body,"Expand storage"),"Full storage offers all three remedies")
	await click(button(g.ui.body,"Find buyers"))
	var offer=button(g.ui.body,"Sign")
	verify(g.page=="Shipping" and offer and g.ui.scroll.get_global_rect().encloses(offer.get_global_rect()),"Full warehouse opens the visible offer list")
	g.build.inspect_at(g.pos(store))
	await frames(3)
	await click(button(g.ui.body,"Open Operations"))
	verify(g.page=="Production" and not g.build.outline.visible,"Production action clears the inspection outline")
	await tap(KEY_ESCAPE)
	g.center=Vector2(-12,40)
	await frames(2)
	await select_plot(g.pos(dock)+Vector2.DOWN*18.)
	verify(g.page=="Inspect" and g.build.pin==dock.id and shows("No signed orders"),"Overhead pier extension selects the dock and identifies missing buyers")
	await click(button(g.ui.body,"Open Shipping"))
	verify(g.page=="Shipping","Dock leads to Shipping")
	await tap(KEY_ESCAPE)
	g.center=Vector2(-12,40)
	await frames(2)
	await select_plot(g.pos(grove))
	verify(g.page=="Inspect" and shows("Gros Michel") and shows("crates/week"),"Grove reports its variety and picking capacity")
	await tap(KEY_ESCAPE)
	g.paused=false
	await tap(KEY_TAB)
	g.yaw=.63
	var c=g.combat
	c.player.position=c.ground(g.pos(stable)+Vector2.DOWN*5.)
	await frames(2)
	verify(g.ui.site_prompt.visible and "Vehicles" in g.ui.site_title.text and "Inspect Donkey stable" in g.status(),"Stable advertises the Vehicles menu and separate inspection")
	await tap(KEY_E)
	verify(g.page=="Logistics" and sim.view.expanded=="Logistics" and not g.ui.site_prompt.visible,"E opens the advertised vehicle controls")
	await tap(KEY_ESCAPE)
	await tap(KEY_I)
	verify(g.page=="Inspect" and shows("No dock vehicle"),"On-foot interaction diagnoses missing haulage")
	await click(button(g.ui.body,"Open Vehicles"))
	verify(g.page=="Logistics" and sim.view.expanded=="Logistics","Stable leads to vehicles in Operations")
	await tap(KEY_ESCAPE)
	verify(g.third and is_equal_approx(g.yaw,.63),"Leaving the journal restores the founder and heading")
	c.player.position=c.ground(g.pos(store)+Vector2.DOWN*7.)
	await frames(2)
	verify(g.ui.site_prompt.visible and "Warehouse" in g.ui.site_title.text and "F   Carry packed" in g.status() and "Inspect" in g.status(),"Stocked warehouse shows separate menu, carry and inspection controls")
	await tap(KEY_E,true)
	verify(g.page=="Production" and sim.view.expanded=="small_warehouse" and shows("500 of 500") and visible_action("Place Small warehouse") and not g.s.has("manual_case"),"E opens Warehouse without taking stock")
	await tap(KEY_ESCAPE)
	await tap(KEY_I,true)
	verify(g.page=="Inspect" and g.build.pin==store.id and sim.stored(sim.e)==500 and not g.s.has("manual_case"),"I inspects a stocked store without taking a crate")
	await tap(KEY_ESCAPE)
	c.player.position=c.ground(g.pos(grove))
	await frames(2)
	verify(g.ui.site_prompt.visible and "Plant trees" in g.ui.site_title.text,"Banana trees show the planting shortcut")
	await tap(KEY_E)
	verify(g.page=="Production" and sim.view.expanded=="farm" and visible_action("Place Banana grove") and sim.stored(sim.e)==500,"E reveals Plant trees and leaves the harvest alone")
	await tap(KEY_ESCAPE)
	c.player.position=c.ground(g.pos(g.sites("packing").front())+Vector2.DOWN*6.)
	await frames(2)
	verify(g.ui.site_prompt.visible and "Packing house" in g.ui.site_title.text,"Packing house shows its own prompt")
	await tap(KEY_ESCAPE)
	verify(g.paused and not g.ui.site_prompt.visible,"Pausing hides the prompt")
	await tap(KEY_ESCAPE)
	verify(g.ui.site_prompt.visible,"Resuming restores the nearby menu")
	await tap(KEY_E)
	verify(g.page=="Production" and sim.view.expanded=="packing" and visible_action("Place Packing house"),"E reveals the packing controls")
	await tap(KEY_ESCAPE)
	c.player.position=c.ground(g.pos(g.sites("cottage").front())+Vector2.DOWN*5.)
	await frames(2)
	verify(g.ui.site_prompt.visible and "Village needs" in g.ui.site_title.text,"Cottages advertise Village needs")
	await tap(KEY_E)
	verify(g.page=="Settlement","E opens needs at a cottage")
	await tap(KEY_ESCAPE)
	c.player.position=c.ground(Vector2(0,30))
	await frames(2)
	verify(not g.ui.site_prompt.visible,"Walking away clears the prompt even on a road")
	c.player.position=c.ground(g.pos(dock)+Vector2.DOWN*12.)
	await frames(2)
	verify(g.ui.site_prompt.visible and "Materials" in g.ui.site_title.text,"The far pier advertises Hale's materials")
	await tap(KEY_I)
	verify(g.page=="Inspect" and g.build.pin==dock.id,"I inspects even at Hale’s market")
	await tap(KEY_ESCAPE)
	c.player.position=c.ground(g.pos(dock)+Vector2.DOWN*2.)
	await tap(KEY_E)
	verify(g.page=="Shipping" and g.build.pin==dock.id,"E opens Shipping on the shore end of the dock")
	await tap(KEY_ESCAPE)
	g.build.choose("farm")
	await tap(KEY_I)
	verify(not g.page and g.build.selected=="farm" and not g.ui.site_prompt.visible,"Inspection cannot interrupt construction")
	g.build.cancel()
	await tap(KEY_TAB)
	store.hp=0
	g.build.inspect_at(g.pos(store))
	verify(shows("Out of service") and shows("Condition   0%"),"Ruins report their condition without claiming stock")
	await click(button(g.ui.body,"Repairs"))
	verify(g.page=="Works" and g.build.pin==store.id,"Repairs retain the selected property")
	g.close_page()
	var extra=g.place("small_warehouse",Vector2(-40,45),.25)
	g.build.inspect_at(g.pos(extra))
	verify(shows("Construction") and shows("1 Week Left") and not shows("% complete") and not shows("Stored here"),"Unfinished storage shows remaining time and stays out of stock figures")
	store.hp=100
	extra.progress=1.
	g.land.refresh()
	sim.add_crates(12)
	g.ui.refresh()
	verify(shows("12 / 250 crates") and shows("512 / 750"),"A second store separates its crates from shared stock")
	g.close_page()
	g.build.inspect_at(g.pos(g.sites("packing").front()))
	verify(shows("Packing capacity") and shows("240 crates/week") and button(g.ui.body,"Open Operations")!=null,"Packing house reports shared capacity and links to Production")
	await frames(3)
	verify(g.ui.scroll.get_h_scroll_bar().max_value<=g.ui.scroll.size.x+2,"Inspection fits the journal without sideways scrolling")
	g.close_page()
	# A camera looking through the crown can hit plain ground behind it.
	var tree=g.land.flora["-8,2"].filter(func(ref):return ref[3]).front()
	var crown=tree[2]*tree[0].mesh.get_aabb().get_center()
	var empty=Vector2(-74,20)
	var eye=crown+(crown-g.land.ground(empty))*5.
	var original_flora=g.land.flora
	g.land.flora={"-8,2":[tree]}  # isolate this canopy from overlapping neighbours
	verify(g.land.resource_patch(empty,eye)==Vector2(-80,20),"Pick an overhanging tree by its canopy")
	g.land.flora=original_flora
	await tap(KEY_TAB)
	for tile in [Vector2(-80,20),Vector2(60,10)]:
		var point=g.land.flora[g.land.resource_key(tile)].filter(func(ref):return ref[3]).front()[2].origin
		c.player.position=point
		await frames(2)
		verify(g.ui.site_prompt.visible and "clearing" in g.ui.site_title.text,"Approaching a natural resource shows the clearing menu")
		await tap(KEY_E)
		verify(g.page=="Inspect" and g.build.land_pin==tile and button(g.ui.body,"Clear "),"E previews the correct resource without clearing it")
		await tap(KEY_ESCAPE)
	await tap(KEY_TAB)
	g.paused=true # Keep the quoted work unchanged across click frames.
	for tile in [Vector2(-80,20),Vector2(60,10)]:
		g.center=tile
		await frames(3)
		var quote=g.build.clearing_task(tile)
		await select_plot(tile)
		verify(g.page=="Inspect" and g.build.outline.visible and g.build.corners.size()==4 and g.build.land_pin==tile,"Clicking "+quote.zone+" highlights its clearing footprint")
		verify(shows(g.build.yield_line(quote.yield_goods)) and shows(g.build.duration(quote.left)),"Preview clearing time and materials for "+quote.zone)
		await click(button(g.ui.body,"Clear "))
		verify(not g.page and g.s.clearing.has(quote) and not g.build.selected,"Clearing action queues the quoted job")
		await select_plot(tile)
		await click(button(g.ui.body,"Cancel clearing"))
		verify(not g.s.clearing,"Reopen a patch and cancel without changing stock")
		g.close_page()
	# Freestanding meadow trees are separate from neighbouring forest plots.
	var trunk=Vector2.INF
	for p in g.land.single_trees:
		if p.length()>53. or g.land.zone(p)!="plain" or g.land.single_trees[p][4]:continue
		if g.s.buildings.any(func(b):return g.build.rect(b).grow(1.).has_point(p)):continue
		trunk=p
		break
	verify(trunk!=Vector2.INF,"Freestanding trees exist on meadow land")
	if trunk!=Vector2.INF:
		g.center=trunk
		await frames(3)
		await select_plot(trunk)
		verify(g.page=="Inspect" and g.build.land_pin==trunk and button(g.ui.body,"Clear tree"),"Click through a single tree to inspect its own clearing action")
		await click(button(g.ui.body,"Clear tree"))
		verify(g.s.clearing.size()==1 and g.build.clearing_tags.has(trunk) and "wk" in g.build.clearing_tags[trunk].text,"Queued tree shows its completion time in the world")
		var wood=g.s.wood
		g.build.tick(120.)
		await frames(2)
		verify(g.s.wood==wood+24 and g.land.single_trees[trunk][4] and not g.build.clearing_tags,"Clearing removes the trunk and timer, and pays once")
		g.land.restore()
		verify(g.land.single_trees[trunk][4] and g.land.resource_kind(trunk)=="plain","Cleared individual tree stays removed after reloading the estate")
	g.build.show_buildings("Village","cottage")
	await frames(5)
	verify(button(g.ui.body,"Place Cottage") and button(g.ui.body,"Materials"),"Build shows the cottage plan and material counter")
	verify(g.ui.scroll.get_h_scroll_bar().max_value<=g.ui.scroll.size.x+2,"The Have and Build board fits the journal")
	await click(button(g.ui.body,"Materials"))
	verify(g.ui.scroll.get_h_scroll_bar().max_value<=g.ui.scroll.size.x+2,"Resource rows fit the journal")
	verify(g.economy.lot_price("wood",1)==30 and g.economy.lot_price("metal",1)==90 and g.economy.lot_price("crates",1)==80 and g.economy.lot_price("stone",1)==60,"New material prices")
	var cash=g.s.cash
	var amount=g.s.stone
	await click(button(g.ui.body,"Buy 1 stone"))
	verify(g.s.cash==cash-g.economy.lot_price("stone",1) and g.s.stone==amount+1,"Buy one stone at Hale's current price")
	await click(button(g.ui.body,"Buildings"))
	verify(button(g.ui.body,"Place Cottage") and g.build.requested=="cottage","Returning from Materials keeps the original plan")
	await click(button(g.ui.body,"Place Cottage"))
	verify(g.build.belt.tools.visible and g.build.selected=="cottage","Overhead placement restores the construction strip")
	await tap(KEY_DOWN)
	verify(g.build.selected=="farm","Change group with down arrow")
	await click(button(g.build.belt.tools,"›"))
	verify(g.build.selected=="packing","Cycle through unlocked plans on the strip")
	await click(button(g.build.belt.tools,"Done"))
	verify(not g.build.selected and not g.build.belt.tools.visible,"Done hides the placement tools")
	g.s.trade_intro="shipping"
	g.center=Vector2(-55,22)
	g.zoom=78.
	g.build.choose_overhead("farm")
	await frames(2)
	verify(g.build.grove_sites.size()==2,"Show two buildable plantation extensions")
	await select_plot(Vector2(-61,-11))
	verify(g.build.grove_sites==[Vector2(-46,-9)] and g.s.buildings.any(func(b):return b.kind=="farm" and g.pos(b)==Vector2(-64,-9)),"Click inside a highlighted grove snaps to the suggested plot")
	print("SUMMARY ",failures," errors")
	quit(failures)
