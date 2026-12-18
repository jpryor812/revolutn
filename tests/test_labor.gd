extends SceneTree
const Town = preload("res://scripts/town/town.gd")
const Stock = preload("res://scripts/core/inventory.gd")
var t := Town.new()
var failures := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ")+what)
	if not ok: failures += 1
func _initialize():
	t.stock=Stock.new()
	t.stock.reset()
	t.buy_plot()
	t.civic.restore_grove=true
	t.civic.shipping=false
	t.hire("chencho","farmer")
	t.hire("tomas","hauler")
	for i in 600: t.tick(1,1)
	check(t.plants().size()==4,"Restored grove")
	t.person("nico").arrives=1
	t.hire("nico","shipper")
	t.civic.shipping=true
	t.route_harvest(false)
	
	check(t.trade.accept(t.trade.offers[0].id),"Signed")
	for i in 7200:
		t.tick(1,1)
		if t.minute>=1440: t.next_day()
	check(t.trade.history.any(func(c):return c.state=="done"),"Five days automated")
	check(t.day==6,"Five complete days")
	t.stock.free()
	quit(failures)
