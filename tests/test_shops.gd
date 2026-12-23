extends SceneTree
const VL=preload("res://scripts/world/village_layout.gd")
var fails=0
func check(ok,title):
	print("PASS " if ok else "FAIL ",title)
	if not ok: fails+=1
func _initialize(): run.call_deferred()
func run():
	var m=load("res://scenes/main.tscn").instantiate()
	m.save_path="/tmp/rhythm_%d.json"%OS.get_process_id()
	root.add_child(m)
	current_scene=m
	for i in 10: await physics_frame
	m._enter_settlement()
	var c=m.day.clock
	var t=m.town_world.town
	var cm=m.campaign.community
	t.buy_plot()
	t.civic.xp_total=400
	t.civic.skills={"Builder":3}
	t.reserve=0
	t.minute=500.
	var j=0
	for id in t.Shops.LIST:
		var spec=t.Shops.LIST[id]
		check(t.Shops.lock_reason(id,spec[1]-1,3)!="" and t.Shops.lock_reason(id,8,spec[2]-1)!="" and t.Shops.lock_reason(id,spec[1],spec[2])=="","Gate "+id)
		m.build_mode.spawn_by_id(id,"furniture",Vector3i(4+j*2,10,0))
		cm.scan()
		check(cm.count(id)==1,"Built "+id)
		t.people[j].arrives=1
		check(t.hire(t.people[j].id,id),"Staff "+id)
		t._new_crate("store",Vector2.ZERO)
		j+=1
	t.Shops.run(t)
	for id in t.Shops.LIST:
		check(t.civic.shop_sales.get(id,{}).get("income",0)>0,"Sales "+id)
	check(t.civic.get("anger",0)==1,"Arms consequence")
	var panel=m.management.panel
	m.management.enter()
	panel.open("Production")
	panel.open("Ledger")
	var books=panel.ledger(t)
	check(books.revenue.filter(func(row):return "est." in row[0] and row[1][0]>0).size()==t.Shops.LIST.size(),"Ledger includes every shop")
	check(t.Shops.visitors(t,"chips",4)>t.Shops.visitors(t,"chips",1),"Sales skill increases local demand")
	panel.open("Hiring")
	panel.open("Settlement")
	panel.dashboard(m.campaign,t)
	await process_frame
	quit(fails)
