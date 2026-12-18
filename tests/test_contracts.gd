extends SceneTree
const Town = preload("res://scripts/town/town.gd")
var fails := 0
func check(ok, what):
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok: fails += 1
func _init():
	var t = Town.new()
	var tr = t.trade
	check(tr.offers.size() >= 3, "morning board has offers (%d)" % tr.offers.size())
	var starter = tr.offers.filter(func(o): return o.get("starter", false))[0]
	check(starter.city == "New Orleans" and starter.crates == 6, "starter contract from New Orleans")
	check(tr.accept(starter.id), "sign it")
	check(tr.loading == starter.id, "pier loads for it")
	# Six fresh crates to the dock at 10am
	t.minute = 600.0
	for i in 6:
		var c = t._new_crate("loose", Vector2.ZERO)
		t._sell(c)
	check(t.count("ship") == 6, "six on the pier")
	var m0 = t.money
	t.minute = 1080.0
	tr.tick()
	check(t.count("sea") == 6 and tr.voyages.size() == 1, "sailed at six")
	# 30 hours later
	t.next_day(); t.minute = 1440.0 + 0
	t.minute = 0.0
	for h in 30:
		t.minute += 60.0
		if t.minute >= 1440.0:
			t.next_day()
		tr.tick()
	check(starter.state == "done" and t.money == m0 + 36 - t.wages_due() * 0, "landed and paid $36 (money %d -> %d)" % [m0, t.money])
	# Rot: a crate left 4 days
	var old = t._new_crate("store", Vector2.ZERO)
	old.born = tr.now() - 97 * 60.0
	tr.tick()
	check(old.get("rot", false), "a crate four days old has turned")
	# No contract: galley pays $2 for 4 a day, rest waits on pier
	tr.loading = 0
	var before = t.money
	for i in 6:
		t._sell(t._new_crate("loose", Vector2.ZERO))
	check(t.money - before == 8 and t.count("ship") == 2, "galley buys four at $2, two wait on the pier")
	# Failure pays a quarter
	var o = tr.offers[0]
	tr.rep = 9
	tr.accept(o.id)
	t.minute += 60
	tr.cancel(o.id)
	check(o.state == "failed" and tr.rep == 7, "tearing up costs reputation")
	# Upgrades
	t.money = 500
	check(tr.buy_upgrade("ice") and tr.sea_ageing() == 0.5, "ice hold halves ageing at sea")
	var s = t.save_state()
	var t2 = Town.new(); t2.load_state(JSON.parse_string(JSON.stringify(s)))
	check(t2.trade.owned.has("ice") and t2.trade.rep == tr.rep and t2.count("ship") == t.count("ship"), "trade survives save and load")
	print("TRADE RULES: %s" % ("PASS" if fails == 0 else "FAIL"))
	quit(1 if fails else 0)
