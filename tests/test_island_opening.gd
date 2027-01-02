extends SceneTree
## Play the opening from the title without granting money, stock, XP or buildings.
var g
var failures=0

func _initialize():
	seed(123)
	run.call_deferred()

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func tap(key):
	for pressed in [true,false]:
		var e=InputEventKey.new()
		e.physical_keycode=key
		e.keycode=key
		e.pressed=pressed
		root.push_input(e,true)
	if g.started and (g.survivor.first_person or not g.survivor.player_camera.current):
		check(false,"Keep third person after "+OS.get_keycode_string(key))

func place(x,z):
	# Turn the orbit toward the tile. Enter still has to aim, validate and pay.
	g.survivor.orbit.look_at(g.land.at(0,Vector2i(x,z)))
	tap(KEY_ENTER)

func next_tool(key):
	tap(KEY_T)
	check(g.builder.active and g.builder.chosen==key and g.builder.row==2,"T selects "+key)

func job(name):
	for cell in g.desk.content.find_children("*","Button",true,false):
		if cell.has_meta("job") and cell.get_meta("worker")==1 and cell.get_meta("job")==name:
			cell.pressed.emit()
			return
	check(false,"Employee can take job "+name)

func act(caption):
	for b in g.desk.content.find_children("*","Button",true,false):
		if b.text==caption and not b.disabled:
			b.pressed.emit()
			return
	check(false,"Available contract action "+caption)

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	g=load("res://scenes/island.tscn").instantiate()
	root.add_child(g)
	current_scene=g
	await process_frame
	tap(KEY_ENTER)
	if not g.started:
		check(false,"Start with the recommended choices")
		quit(1)
		return
	var f=g.firms[0]
	var start=g.now
	check(f.cash==2500 and f.workers.size()==2 and g.worker(f,"farmer") and g.worker(f,"guard"),"Recommended start has $2,500, farmer and guard")
	g.survivor.position=g.land.at(0,Vector2i(7,13))+Vector3.UP*.1
	for i in 12: await physics_frame
	next_tool("cottage")
	place(4,14)
	for part in ["doorway","house_wall","house_wall","house_wall","roof"]:
		check(g.builder.chosen==part and not g.count(f,"cottage"),"Only a full house counts, placing "+part)
		place(4,14)
	check(g.count(f,"cottage")==1 and f.cash==2380,"Six paid pieces finish the first house")
	next_tool("well")
	place(6,14)
	next_tool("coop")
	place(9,14)
	check(g.economy.needs(f)=="","Food, water and housing cover all three people")
	tap(KEY_B)
	tap(KEY_B)
	for key in [KEY_UP,KEY_UP,KEY_RIGHT,KEY_DOWN,KEY_DOWN]: tap(key)
	check(g.builder.active and g.builder.chosen=="dirt" and g.builder.row==2,"B and arrow keys reach Shipping, Production and banana plots")
	for tool in ["dirt","tree"]:
		next_tool(tool)
		for z in range(10,13):
			for x in range(4,8): place(x,z)
	check(f.buildings.filter(func(b):return b.key=="dirt" and b.planted).size()==12,"T transitions from laying to planting all twelve plots")
	next_tool("warehouse")
	place(10,11)
	next_tool("road")
	for z in range(12,16): place(8,z)
	next_tool("cart")
	tap(KEY_ENTER)
	check(g.economy.route(f).size()==4 and f.cart==1 and f.cash==1691 and f.stats.spent==809,"Four road tiles and one cart leave $1,691")
	tap(KEY_J)
	job("guard")
	check(g.economy.haul_problem(f)=="Assign a farmer in Staff","No automatic hauling without farmer")
	tap(KEY_T)
	check(paused and g.desk.visible and g.desk.page=="Staff","T requires a farmer before suggesting a contract")
	job("farmer")
	tap(KEY_T)
	check(paused and g.desk.visible and g.desk.page=="Contracts","Restored route leads to Contracts")
	var order=f.offers[0]
	tap(KEY_T)
	check(g.desk.page=="Staff","Move to hiring")
	check(f.offers.size()==2 and not f.orders and not f.bids and f.cash==1691,"T skips review without signing, passing or buying")
	tap(KEY_O)
	act("Sign")
	act("Pass")
	check(order.state=="signed" and order.crates==12 and f.bids.size()==1 and not f.offers,"Sign Havana and pass the other offer to auction")
	tap(KEY_ESCAPE)
	g._process(239.)
	check(g.now==start and not paused and not f.stats.grown and order.state=="signed","Planning cannot advance production")
	tap(KEY_Y)
	act("Start night")
	g.turns.tick(360./340.)
	check(is_equal_approx(g.now-start,360.) and f.crates==12 and f.cart_load==12 and not f.dock_crates,"First harvest loads the cart during dispatch")
	g.turns.tick(5.)
	check(g.turns.phase=="Defense" and f.stats.shipped==12 and order.state=="sailing" and order.due==3,"Day 1 delivery ships exactly once for Day 3 settlement")
	tap(KEY_L)
	check(g.desk.page=="Ledger" and "Day 3" in g.desk.next_payout and not g.desk.shipping_alert,"Ledger replaces the shortage with a payout")
	tap(KEY_ESCAPE)
	await process_frame
	check(not g.survivor.first_person and g.survivor.player_camera.current,"Return to third person")
	quit(failures)
