extends "res://tests/test_hq_controls.gd"
## Exercise the actual skirmish and refuse loot before the escort retreats.
func run():
	preload("res://scripts/fx/sfx.gd").muted=true
	seed(140)
	g=load("res://scenes/hq.tscn").instantiate()
	g.intro=false
	root.add_child(g)
	current_scene=g
	g.set_process(false)
	g.launch_week.start(g)
	var week=g.s.launch_week
	g.s.hour=week.morning+12.
	g.launch_week.tick(g)
	for i in 4:await process_frame
	await click(button(g.ui.pop,"Intercept in third person"))
	verify(g.battle and g.third and not g.frozen() and g.mission=="cart" and g.combat.remaining()==4,"Intercept the noon cart against four guards on foot")
	var c=g.combat
	var wagon=c.site.point(c.site.WAGON)
	verify(not c.friends and c.player.position.distance_to(wagon)>65.,"Founder starts alone beyond the bend")
	g.ui.frame(.033)
	verify(g.ui.compass.objective==wagon and g.ui.minimap.objective==wagon and not c.alive,"Gold objective guides the founder without giving enemy positions away")
	var initial=c.foes.map(func(a):return a.position)
	for tick in 150:c.frame(1./30.)
	verify(c.foes.map(func(a):return a.position)==initial and not c.site.alerted,"Escort waits by the supply wagon")
	c.shooter.crouch_toggled=true
	for tick in 1150:
		if c.player.position.z< -9.:break
		var to=c.site.point(c.site.on_trail(c.player.position.z-1.5))
		c.move_dir=c.player.position.direction_to(to)
		c.frame(1./30.)
	c.move_dir=Vector3.ZERO
	verify(not c.site.alerted and c.player.position.distance_to(wagon)<17.,"Walk the original curved trail and sneak up behind the escort")
	var stock=Vector3i(g.s.wood,g.s.metal,g.s.stone)
	g.CartLoot.collect(g)
	verify(stock==Vector3i(g.s.wood,g.s.metal,g.s.stone),"Cannot loot while fighting")
	await defend_patrol()
	verify(c.site.alerted,"Opening fire alerts the escort")
	for i in 4:await process_frame
	print("Combat ended with ",g.s.kills," knockouts, ",g.s.ammo," bananas left and ",g.combat.hp," HP.")
	verify(not g.battle and g.s.kills==4 and week.cart=="loot" and not g.ui.pop.visible,"All four escorts retreat before the looting step")
	g.ui.frame(.033)
	verify(g.ui.compass.objective==wagon and g.ui.minimap.objective==wagon,"Wagon marker returns")
	c.player.position=c.site.point(c.site.on_trail(c.site.WAGON.y+8.))
	await key(KEY_E)
	verify(g.mission=="cart" and not g.ui.pop.visible and week.cart=="loot","Cannot loot at a distance")
	for i in 130:
		if g.CartLoot.distance(g)<=3.:break
		c.move_dir=c.player.position.direction_to(c.site.point(c.site.on_trail(c.player.position.z-1.5)))
		c.frame(1./30.)
	c.move_dir=Vector3.ZERO
	print("Distance at wagon ",g.CartLoot.distance(g)," ",g.status())
	verify("Loot" in g.status(),"Walk up to wagon and receive the E hint")
	await key(KEY_E)
	for i in 3:await process_frame
	var sale=button(g.ui.pop,"Sell to Hale")
	var worth=(g.economy.lot_price("wood",30)+g.economy.lot_price("metal",30)+g.economy.lot_price("stone",15))/2
	verify(sale and g.CartLoot.Print.Paper.dollars(worth) in sale.text,"Hale offers half the purchase price")
	var icons=g.ui.dialog.find_children("*","Control",true,false).filter(func(child):return child.get_script()==g.CartLoot.Print.Stock)
	verify(icons.size()==3,"Receipt shows wood, metal and stone illustrations")
	await click(button(g.ui.pop,"Keep the cargo"))
	verify(not g.mission and not g.third and button(g.ui.pop,"Build"),"Return to settlement and prompt generator and recruiting tower")
	g.CartLoot.collect(g)
	verify(Vector3i(g.s.wood,g.s.metal,g.s.stone)-stock==Vector3i(30,30,15),"Loot grants exactly 30 wood, 30 metal and 15 stone once")
	g.ui.choose(Callable())
	var convoy=g.council.c
	convoy.convoy=g.now()+24.
	convoy.cart_size=4
	convoy.cart_cash=222
	convoy.cart_source=-1
	g.council.intercept()
	g.combat.resolve(true)
	verify(g.mission=="cart" and g.third and not g.ui.pop.visible,"Recurring personal convoy also awaits collection")
	c.player.position=wagon+Vector3(2,0,0)
	var cash=g.s.cash
	var wood=g.s.wood
	await key(KEY_E)
	for i in 3:await process_frame
	await click(button(g.ui.pop,"Sell to Hale"))
	worth=(g.economy.lot_price("wood",20)+g.economy.lot_price("metal",12)+g.economy.lot_price("crates",24))/2
	verify(g.s.cash==cash+222+worth and g.s.wood==wood and not g.mission,"Sale grants proceeds instead of cargo")
	print("SUMMARY ",failures," errors")
	quit(failures)
