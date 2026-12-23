extends SceneTree
func _initialize():
	var t=preload("res://scripts/town/town.gd").new()
	t.stock=preload("res://scripts/core/inventory.gd").new()
	t.stock.reset()
	t.buy_plot()
	t.civic.shipping=true
	for p in t.present(): t.hire(p.id,"farmer")
	var tr=t.trade
	var o=tr._offer_from(tr.port("havana"),"Test",20,5,2.)
	tr.set_ship_by(o,3)
	tr.offers=[o]
	var base=tr.total(o)
	for p in t.hired(): assert(t.assign(p.id,"shipper"))
	assert(tr.total(o)==base)
	t.minute+=14
	for p in t.hired():
		assert(t.assign(p.id,"farmer"))
		assert(t.assign(p.id,"shipper"))
	t.minute+=1
	assert(tr.total(o)>base)
	assert(tr.accept(o.id))
	var snapshot=t.save_state().duplicate(true)
	t.load_state(snapshot)
	for p in t.hired():
		assert(t.shift_left(p)==1425)
		assert(not t.assign(p.id,"farmer"))
		t.dismiss(p.id)
		assert(p.hired)
	var arrival=t.add_resident("New arrival",Vector2.ZERO)
	assert(t.hire(arrival.id,"farmer"))
	t.day+=1
	t.minute-=15
	for p in t.hired(): assert(t.assign(p.id,"farmer"))
	print("PASS Shift grace, signing, save, dismissal and 24-hour unlock")
	var duration=t.grow_minutes()
	for j in 6:
		t.civic.productivity=t.productivity_for(j*10)
		assert(t.productivity()==mini(20,j*5))
		assert(is_equal_approx(t.grow_minutes()*(1.+.01*t.productivity()),duration))
	print("PASS Happiness growth tiers and cap")
	t.civic.specialists={"Accountant":3,"Negotiator":4}
	t.civic.varieties=["Gros Michel","Cavendish"]
	for j in 10:
		t.day+=1
		tr.morning()
		for c in tr.offers:
			if c.get("strain","")!="Cavendish": continue
			assert(c.price<=6 and tr.total(c)<=400 and tr.total(c)<=6*c.crates)
	var common=tr.variety_offer("Cavendish",1000,40,false)
	assert(common.crates==66 and tr.total(common)==396)
	assert(tr.total(tr.variety_offer("Golden Emperor",50,24,false))==1200)
	print("PASS Variety ceilings, including sales and specialist bonuses")
	t.civic.benefits=["engineer"]
	t.money=100
	for i in 5: assert(t.buy_material("wood",4))
	assert(t.money==82)
	print("PASS Engineering discount carries over between purchases")
	t.stock.free()
	quit()
