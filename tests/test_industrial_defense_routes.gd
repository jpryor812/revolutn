extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const F=preload("res://scripts/town/freight.gd")
const S=F.Safety
var failed=0
func check(ok,msg):
	print("PASS " if ok else "FAIL ",msg)
	if not ok: failed+=1
func _initialize():
	var t=Town.new()
	t.civic.bay="home"
	var id=F.buy(t,"pack")
	var r=F.routes(t)[id]
	r.cargo=[{"n":4,"born":360,"strain":"Gros Michel","origin":"bay","batch":"1"}]
	t.day=3
	var at=t.trade.now()
	S.attack(t,r,"bay",at,0)
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	r=F.routes(t)[id]
	check(r.threat.until==at+90,"Telegram deadline survives save")
	var before=t.money
	check(S.resolve(t,r,"rescue") and not S.resolve(t,r,"rescue") and t.money==before-15 and F.count(r.cargo)==4,"Paid rescue once")
	S.attack(t,r,"bay",at,0)
	t.minute+=91
	F.tick(t)
	check(not r.cargo and t.civic.estates.bay.loyalty==72,"Timeout loses cargo and loyalty once")
	t.civic.distress=3
	t.owed=8
	t.civic.estates.bay.stock=[]
	t.minute+=360
	F.tick(t)
	check(not t.civic.estates.bay.stock,"Partner harvest paused")
	quit(failed)
