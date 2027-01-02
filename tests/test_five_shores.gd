extends SceneTree
## Run via tools/check_charter.zsh five_shores to isolate the island save.
var g
var errors=0

func _initialize():
	seed(312)
	run.call_deferred()

func expect(ok,msg):
	print("PASS " if ok else "FAIL ",msg)
	if not ok: errors+=1

func boot():
	g=load("res://scenes/island.tscn").instantiate()
	root.add_child(g)
	current_scene=g

func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	boot()
	await process_frame
	g.start(["farmer","sales","farmer","guard"],"Golden Coast","Mercedes")
	g.set_process(false)
	var f=g.firms[0]
	expect(g.firms.size()==5 and g.firms.all(func(x):return x.cash==2500 and not x.buildings and x.workers.size()==2 and x.plots.size()==16 and not x.cart and x.ships.size()==1),"All founders start on equal footing")
	expect(f.name=="Golden Coast" and g.founder=="Mercedes" and g.skill(f,"farmer")==4 and g.skill(f,"guard")==3 and g.skill(f,"botanist")==1,"Founder and employee specialties")
	expect(g.survivor.active and not g.survivor.first_person and g.survivor.mag>0,"Third-person revolver on arrival")
	for i in 5:
		expect(g.island.allowed(g.land.dock(i)) and g.island.allowed(g.land.center(i)),"Dock and plateau %d"%i)
	expect(not g.island.allowed(Vector3(0,14,0)),"No shortcut through palace valley")
	g.next_step()
	expect(g.builder.active and g.builder.chosen=="cottage","T opens cottage")
	expect(g.builder.purchase(Vector2i(3,5)),"Live foundation purchase")
	for bit in g.land.HOUSE_PARTS:
		expect(g.builder.purchase(Vector2i(3,5)),"Live placement "+g.land.piece_name(bit))
	g.builder.close()
	for entry in [["well",3,8],["coop",4,8],["warehouse",6,9]]:
		expect(g.land.build(f,entry[0],Vector2i(entry[1],entry[2])),"Place "+entry[0])
	for i in 12:
		var plot=g.land.build(f,"dirt",Vector2i(10+i%4,4+i/4))
		expect(plot and g.land.plant(f,plot),"Plant plot "+str(i))
	expect(g.economy.buy_cart(f),"Purchase a cart")
	var order=f.offers[0]
	expect(g.market.sign(f,order),"Sign starter contract")
	g.advance(371.)
	expect(f.crates==12 and f.dock_crates==0 and f.stats.shipped==0,"First harvest waits for the road")
	expect(g.firms.slice(1).all(func(r):return r.buildings.size()>4 and r.cash<2500),"Rival spending produces visible settlements")
	for z in range(12,16): g.land.build(f,"road",Vector2i(7,z))
	g.economy.assign(f,f.workers[0],"guard")
	g.advance(50.)
	expect(not f.dock_crates and not f.stats.shipped,"No farmer means no sailing")
	g.economy.assign(f,f.workers[0],"farmer")
	g.advance(45.)
	expect(f.stats.shipped==12 and order.state=="sailing" and order.due==3,"Day 1 departure via staffed route")
	g.builder.sync()
	g.crew.tick(.1)
	g.hud.refresh()
	for panel in ["Ledger","Staff","Research","Scouts","Companies","Fleet","Contracts","Night","Help"]:
		g.open_page(panel)
		await process_frame
		expect(g.desk.visible and paused,panel+" pauses the world")
		g.desk.close()
		g.set_modal(false)
	if ProjectSettings.get_setting("application/config/name").begins_with("BananaTest-"):
		expect(g.save_game(),"Island checkpoint")
		var balance=f.cash
		var clock=g.now
		g.free()
		boot()
		expect(g.restore(),"Restore checkpoint")
		g.set_process(false)
		f=g.firms[0]
		expect(g.now==clock and f.cash==balance and f.stats.shipped==12 and f.orders[0].state=="sailing" and g.economy.route(f).size()==4,"Voyage, clock, money and roads survive")
	expect(g.turns.launch(),"Commit plans")
	g.turns.tick(5.)
	expect(g.night and f.raided==1 and g.combat.remaining(0)>0,"Government reaches home on the first night")
	for i in 14: await physics_frame
	expect(g.firms.all(func(r):return r.raided==1),"Every port targeted by the end of night one")
	for i in 3:
		if i:
			g.turns.launch()
			g.turns.tick(5.)
		for id in g.combat.waves.keys(): g.combat.finish(id,g.combat.waves[id])
		g.turns.tick(.5)
		expect(g.turns.end_day(),"Manual end of night "+str(i+1))
		if i<2: expect(not f.stats.paid_orders,"No early payout")
	expect(g.day==4 and f.stats.paid_orders==1 and f.stats.sales>0,"First payout on Day 3")
	print("ISLAND FAILURES ",errors)
	quit(errors)
