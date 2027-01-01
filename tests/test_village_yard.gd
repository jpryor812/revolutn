extends SceneTree
const VL=preload("res://scripts/world/village_layout.gd")
var errors=0

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors+=1

func _initialize():
	play.call_deferred()

func play():
	var main=load("res://scenes/standalone.tscn").instantiate()
	main.save_path="user://yard_test.json"
	root.add_child(main)
	current_scene=main
	for i in 8: await physics_frame
	main._enter_settlement(true)
	var w=main.town_world
	var t=w.town
	var mode=main.build_mode
	var loc=VL.at(VL.STOREHOUSE)
	check(not main.management.has_landmark("Warehouse") and not main.management.has_landmark("Cart") and w.floor_art.shelf==null and not w.traffic.first_cart() and not t.near_store(VL.STOREHOUSE),"Empty yard has no starter shelf, cart or pickup")
	main.management.set_build(true)
	mode.material=0
	mode.pieces=mode.Catalog.pieces()
	mode.select(mode.pieces.find(mode.Catalog.get_def("warehouse")))
	t.stock.add("wood",20)
	mode._compute_target({"position":loc,"normal":Vector3.UP},null,Vector3.FORWARD)
	check(mode.target.reason=="","Warehouse fits at former shelf site "+str(mode.target.reason))
	mode._compute_target({"position":loc+Vector3(0,0,7),"normal":Vector3.UP},null,Vector3.FORWARD)
	check(mode.target.reason=="","Warehouse fits behind shelf site "+str(mode.target.reason))
	mode.place()
	for i in 6: await process_frame
	mode.set_enabled(false)
	main.campaign.open_tab("Ledger")
	check(t.storage_limit()==80 and not t.storage_sites.is_empty() and w.floor_art.display_slots()==8,"Paid store supplies 80 spaces and visible crate bays")
	if t.storage_sites:
		check(main.management.location("Warehouse").distance_to(VL.at(t.storage_sites[0]))<1,"Pin is on real warehouse")
		t._new_crate("store",t.storage_sites[0])
		t._new_crate("ship",VL.DOCK)
		var prompts=main.interactions.options(t.storage_sites[0]).filter(func(o):return o.key=="store")
		check(prompts.size()==1 and prompts[0].text.contains("2 / 80 used") and prompts[0].text.contains("1 inside"),"Warehouse doors include staged cargo in capacity and show physical inventory")
	var id=t.Freight.buy_cart(t)
	for i in 6: await process_frame
	var cart=w.traffic.first_cart()
	check(paused and cart and cart.global_position.distance_to(loc)<.25,"Purchased cart parks at former rack while paused")
	if cart: check(main.management.location("Cart")==cart.global_position,"Cart pin follows vehicle")
	var second=t.Freight.buy_cart(t)
	for i in 3: await process_frame
	var rigs=w.traffic.rigs
	check(rigs.has(second) and rigs[second].units[0].visible and rigs[second].units[0].global_position.distance_to(loc)>=3.,"A second cart gets a clear parking space")
	t.Freight.retire(t,second)
	main.management.set_build(true)
	mode.material=0
	mode.pieces=mode.Catalog.pieces()
	mode.select(mode.pieces.find(mode.Catalog.get_def("warehouse")))
	t.stock.add("stone",4)
	mode._compute_target({"position":loc,"normal":Vector3.UP},null,Vector3.FORWARD)
	mode.place()
	for i in 6: await process_frame
	check(t.storage_limit()==160 and cart and cart.visible and cart.global_position.distance_to(loc)>=3.,"Building on the parking spot moves the cart to a clear space")
	t.Freight.retire(t,id)
	for i in 3: await process_frame
	check(not w.traffic.first_cart(),"Retired cart clears the yard")
	quit(1 if errors else 0)
