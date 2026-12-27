extends SceneTree
## Independent milestone review. Exercise actual journal controls, then branch
## a loaded save to compare an uninterrupted driver with one knocked out.
const Town=preload("res://scripts/town/town.gd")
const Freight=preload("res://scripts/town/freight.gd")
var failures:=0
func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func _initialize():
	run.call_deferred()

func press(panel,prefix):
	for b in panel.find_children("*","Button",true,false):
		if b.text.begins_with(prefix) and b.is_visible_in_tree() and not b.disabled:
			b.pressed.emit()
			return true
	print("Available: ",panel.find_children("*","Button",true,false).map(func(b):return b.text))
	return false

func run():
	var main=load("res://scenes/main.tscn").instantiate()
	main.save_path="user://oversight.json"
	root.add_child(main)
	current_scene=main
	for i in 10: await physics_frame
	main._enter_settlement()
	main.story._accept()
	await create_timer(.4).timeout
	var m=main.management
	var t=m.town
	t.civic.bay="home"
	t.civic.partners=1
	t.money=100 # simulated proceeds after the raid
	Freight.tick(t)
	m.enter()
	await create_timer(1.1).timeout
	m.panel.open("Production")
	await process_frame
	check(press(m.panel,"Logistics"),"Production links to partner controls")
	await process_frame
	check(m.panel.page=="Logistics","Logistics opens")
	var start=t.money
	check(press(m.panel,"Buy $50") and t.money==start-50,"Purchase through journal debits exactly $50")
	t.hire("chencho","farmer")
	m.panel.refresh()
	await process_frame
	var p=t.person("chencho")
	check(press(m.panel,p.name) and Freight.assigned(t,p),"Assign driver through journal")
	if Freight.assigned(t,p):
		probe(JSON.parse_string(JSON.stringify(t.save_state())))
	print("OVERSIGHT failures ",failures)
	quit(failures)

func probe(state):
	var t=Town.new()
	t.load_state(state)
	var r=Freight.routes(t).values()[0]
	var horizon=t.trade.now()+600.
	var forecast=Freight.forecast(t,horizon)
	check(Freight.count(forecast)==4,"Forecast after restore")
	if not forecast:return
	var arrival=forecast[0].at
	t.minute=arrival-1.-(t.day-1)*1440.
	Freight.tick(t)
	check(Freight.count(r.cargo)==4 and not Freight.assign(t,"rig1",""),"Loaded route locks driver")
	var loaded=JSON.parse_string(JSON.stringify(t.save_state()))
	t.minute+=1.
	Freight.tick(t)
	check(t.count("store")==4,"On-time unload")
	t.load_state(loaded)
	t.bonk("chencho",90.)
	t.minute+=1.
	Freight.tick(t)
	check(t.count("store")==0 and Freight.count(Freight.routes(t).values()[0].cargo)==4,"Unconscious driver holds the load")
