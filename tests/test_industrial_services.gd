extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Catalog=preload("res://scripts/build/piece_catalog.gd")
const Piece=preload("res://scripts/build/buildable.gd")
const Payroll=preload("res://scripts/town/payroll.gd")
var failures:=0

func check(ok:bool,label:String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func _initialize():
	run.call_deferred()

func run():
	var t=Town.new()
	var cm=load("res://scripts/town/community.gd").new()
	cm.t=t
	cm.wires=Node3D.new()
	root.add_child(cm.wires)
	for id in ["generator","icehouse","industrial","auto_peel","mortar","balcony","rack","wood_doorway","wood_window","metal_roof","wood_wall__stone"]:
		var p=Piece.new()
		root.add_child(p)
		p.setup(Catalog.get_def(id))
		p.slot=p.def.slot
		cm.structures[id]=[p]
		check(p.find_children("*","CollisionShape3D",false,false).size()>0,"Physical collider "+id)
	cm.wire_up()
	var gen=cm.structures.generator[0]
	check(cm.used_power(gen)==4 and cm.count("industrial")==1 and cm.count("auto_peel")==0,"Four power budget")
	check(cm.wire_problem(Vector3.ZERO,"auto_peel")!="","Predict three-power shortfall")
	gen.take_damage(99999)
	cm.wire_up()
	check(gen.repairable() and cm.live.is_empty(),"Broken generator disables both coolers")
	gen.health=gen.max_health
	gen.position.x=15.
	cm.wire_up()
	check(cm.live.is_empty(),"Cable stops at 14 metres")
	gen.position.x=14.
	cm.wire_up()
	check(cm.count("icehouse")==1,"Restored generator powers cold storage")
	t.set_facilities({"warehouse":true,"rack":4,"icehouse":true,"industrial":true})
	check(t.storage_limit()==1040 and is_equal_approx(t.storage_rate(),1./3),"Industrial storage")
	for i in 20: t._new_crate("store",Vector2.ZERO)
	t.set_facilities({})
	check(t.storage_free()==0 and t.count("store")==20 and t.count("loose")==0,"Damaged racks retain existing stock and block intake")
	t=Town.new()
	t.civic.shipping=true
	t.civic.briefed=true
	t.loses_workers=true
	for id in ["chencho","tomas"]: t.hire(id,"farmer")
	t.money=-3
	var expected=0
	for day in 3:
		t.next_day()
		expected+=t.wages_due()-t.owed
		t.payday()
		t.payday()
		check(t.owed==expected and t.civic.distress==day+1,"Debt without overdraft day %d"%(day+1))
	check(Payroll.insolvent(t) and t.hired().size()==1 and t.owed==expected,"One departure keeps unpaid wages")
	t.money=2
	check(Payroll.repay(t) and t.owed==expected-2 and t.money==0 and not Payroll.repay(t),"Partial arrears, no duplicate charge")
	t.load_state(JSON.parse_string(JSON.stringify(t.save_state())))
	t.money=expected-2
	check(Payroll.repay(t) and not Payroll.insolvent(t) and t.owed==0,"Recover after reload")
	var inventory=preload("res://scripts/core/inventory.gd").new()
	inventory.reset()
	cm.t=t
	t.stock=inventory
	cm.request_tick()
	var id=t.civic.resident_request.id
	check(cm.help_resident(id) and inventory.count("wood")==2 and not cm.help_resident(id),"Supply request consumes once")
	check(cm.amenity_total()==4 and cm.amenity_points("park",3)==6,"Mood and diminishing parks")
	t.day+=3
	cm.request_tick()
	t.day+=2
	cm.request_tick()
	check(cm.amenity_total()==-2 and not t.civic.has("resident_request"),"Missed request affects happiness")
	t.civic.shops={"stand":[0,0]}
	var seller=t.hired()[0]
	t.assign(seller.id,"shipper",-1,true)
	check(t.sales_bonus()>0,"Office gives contract bonus")
	t.assign(seller.id,"stand",-1,true)
	check(t.sales_bonus()==0 and t.Shops.visitors(t,"stand")>0,"Shop excludes office benefit")
	inventory.free()
	cm.badge.free()
	cm.clocks.sim.free()
	cm.clocks.free()
	cm.free()
	quit(failures)
