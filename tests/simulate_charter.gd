extends SceneTree
## Controlled comparison. Physical farmer state and logistics, no manual work,
## rival bids, story, defenses or simulated expenses for unbuilt settlements.
const Town=preload("res://scripts/town/town.gd")
const Stock=preload("res://scripts/core/inventory.gd")
var failures=0

func run(days,life,expand):
	var t=Town.new()
	t.stock=Stock.new()
	t.stock.reset()
	t.trade.data().shelf_hours=life
	t.buy_plot()
	for name in ["chencho","tomas"]: t.hire(name,"farmer")
	for name in ["lupe","beto"]: t.hire(name,"guard")
	t.civic.shipping=true
	t.civic.sell_extra=false
	t.civic.dividend_pct=3
	t.civic.tracking_start=t.trade.now()
	t.route_harvest(false)
	# Start with the four tutorial trees and charge for the next eight,
	# the original warehouse and a second yield tier in the larger farm.
	for j in 2:
		t.suckers+=1
		t.plant_at(t.next_free_plot())
	t.book(-250,"civic","Warehouse")
	t.set_facilities({"warehouse":true})
	if expand:
		for i in 2:t.expand()
		for i in 8:
			t.buy_seed()
			t.plant_at(t.next_free_plot())
		t.upgrade_yield()
	var first=-1.
	var lowest=t.money
	var lost=0
	var gross=0
	var completed=0
	var missed=0
	var stamp=Time.get_ticks_msec()
	for day in days:
		if not t.trade.planned():
			for o in t.trade.offers:
				if o.crates<=maxi(50,t.plants().size()*t.yield_size()*2) and t.trade.accept(o.id): break
		while t.minute<1440.:
			var step=minf(3.,1440.-t.minute)
			t.tick(step,step)
			if first<0 and t.trade.history: first=t.trade.now()
		lost+=int(t.civic.get("crate_waste",0))
		t.next_day()
		t.payday()
		lowest=mini(t.money,lowest)
		if t.storage_used()>t.storage_limit():failures+=1
		if day%7==6:
			var before=t.money
			t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
			if t.money!=before:failures+=1
	for c in t.trade.contracts:
		if c.state=="done":
			gross+=int(c.paid)
			completed+=1
		elif c.state=="failed":missed+=1
	var cash=8000
	for line in t.ledger: cash+=int(line.amount)
	if cash!=t.money or first<0: failures+=1
	print("RESULT ",JSON.stringify({"days":days,"trees":t.plants().size(),"shelf_hours":life,"packed":t.crates_grown(),"spoiled":lost,"on_hand":t.storage_used(),"missed":missed,"paid":completed,"gross":gross,"low":lowest,"cash":t.money,"first_return_minute":first,"elapsed_ms":Time.get_ticks_msec()-stamp}))
	t.stock.free()

func _initialize():
	var data=Town.Trade.data()
	var saved=data.shelf_hours
	for expand in [false,true]:
		for life in [48,72]: run(21,life,expand)
	data.shelf_hours=saved
	print("ACCOUNTING FAILURES ",failures)
	quit(failures)
