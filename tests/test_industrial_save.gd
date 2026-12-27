extends SceneTree
const Town=preload("res://scripts/town/town.gd")
func _initialize():
	var t=Town.new()
	t.book(8,"sales","Landing","landing:1")
	var x=t._new_crate("store",Vector2.ZERO)
	x.bought=true
	x.origin="bay"
	var fixture=JSON.parse_string(JSON.stringify(t.save_state()))
	t.load_state(fixture)
	assert(t.money==108 and not t.book(8,"sales","Landing","landing:1"))
	assert(t.crate(1).bought and t.crate(1).origin=="bay")
	fixture.version=3
	fixture.erase("next_crate")
	fixture.ledger[0].erase("id")
	fixture.civic.erase("transactions")
	fixture.civic.bay="home"
	t.load_state(fixture)
	assert(t._new_crate("hands",Vector2.ZERO).id==2)
	assert(t.ledger[0].id=="legacy:0")
	assert(t.civic.estates.bay.next==720)
	assert(t.book(1,"sales","New order","landing:2"))
	assert(not fixture.civic.has("transactions"))
	print("PASS  legacy, replay, provenance, estate, fixture isolation")
	quit()
