extends SceneTree

var land=preload("res://scripts/island/land.gd").new()
var builder=preload("res://scripts/island/builder.gd").new()
var firms=[]
var now=360.
var avatar=CharacterBody3D.new()
var survivor={"player_camera":Camera3D.new(),"global_position":Vector3(-1,14,120),
	"CAPSULE_RADIUS":preload("res://scripts/player.gd").CAPSULE_RADIUS,
	"health":preload("res://scripts/combat/health.gd").new()}
var market={"ships":{"schooner":{"title":"Schooner","price":700,"capacity":160}}}
var errors=0

func _initialize():
	run.call_deferred()

func pay(f,cost,_reason):
	if f.cash<cost:return false
	f.cash-=cost
	return true

func credit(f,amount,_reason): f.cash+=amount
func award(_f,_xp): pass
func changed():pass
func notify(_why):pass

func check(ok,what):
	if not ok:
		print("FAIL ",what)
		errors+=1

func point_at(c):
	var point=land.at(0,c)
	survivor.player_camera.look_at_from_position(point+Vector3(0,6,5),point)
	builder.aim()
	check(builder.target==c,"Aim at "+str(c))

func mouse(button,pressed=true,pos=Vector2.ZERO):
	var e=InputEventMouseButton.new()
	e.button_index=button
	e.pressed=pressed
	e.position=pos
	e.global_position=pos
	if not builder.handle(e):root.push_input(e,true)

func keypress(code,pressed=true):
	var e=InputEventKey.new()
	e.physical_keycode=code
	e.pressed=pressed
	builder.handle(e)

func run():
	land.setup(self)
	var f=land.create(0)
	f.merge({"level":10,"cash":50000,"id":0})
	firms.append(f)
	root.add_child(avatar)
	avatar.add_child(survivor.health)
	avatar.add_child(survivor.player_camera)
	survivor.player_camera.position=survivor.global_position
	root.add_child(builder)
	builder.setup(self)
	builder.open()
	await process_frame
	await process_frame
	keypress(KEY_ALT)
	var tab=builder.pane.get_child(0).get_child(1)
	var pos=tab.get_global_rect().get_center()
	mouse(MOUSE_BUTTON_LEFT,true,pos)
	mouse(MOUSE_BUTTON_LEFT,false,pos)
	check(builder.chosen=="dirt" and builder.cursor,"Pointer selects Shipping")
	keypress(KEY_ALT,false)
	mouse(MOUSE_BUTTON_WHEEL_DOWN)
	check(builder.chosen=="tree","Wheel selects adjacent tool")
	keypress(KEY_1)
	check(builder.chosen=="dirt","Number selects first tool")
	builder.open("Defense","wall")
	var place=Vector2i(10,10)
	builder.open("Defense","tower")
	point_at(place)
	check(builder.coverage.visible and builder.coverage.mesh,"Show tower range")
	var short_range=builder.coverage.mesh
	builder.open("Defense","mortar")
	check(builder.coverage.visible and builder.coverage.mesh!=short_range,"Separate mortar ranges")
	builder.open("Defense","wall")
	check(not builder.coverage.visible,"No stale range when switching back to a wall")
	survivor.global_position=land.at(0,place)+Vector3.RIGHT*1.6
	check(builder.problem(place)=="Step outside the footprint","Capsule extends across tile edge")
	survivor.global_position=land.dock(0)
	builder.open("Storage","depot")
	var edge=land.at(0,Vector2i(10,15))
	survivor.player_camera.look_at_from_position(edge+Vector3(0,6,5),edge)
	builder.aim()
	check(not builder.ghost.visible and not builder.marker.visible,"Oversized footprint hidden off shore")
	for key in land.specs:
		builder.open("",key)
		check(builder.chosen==key,"Select "+key)
		var built=false
		for j in 256:
			var c=Vector2i(j%16,j/16)
			if builder.problem(c)=="":
				built=builder.purchase(c)
				break
		check(built,"Place "+key)
	check(builder.sites.size()==land.specs.size(),"All buildings visible")
	var grid=builder.grid.mesh
	var plot=f.buildings[0]
	var site=builder.sites["0/%d"%plot.id]
	var mound=site.get_child(0)
	builder.open("Production","dirt")
	check(builder.problem(land.DOCK_ROADS[0])=="Reserved for the dock road","Dock entry kept clear")
	builder.open("Production","tree")
	check(builder.purchase(Vector2i.ZERO),"Plant")
	check(site.stage==0 and not builder.purchase(Vector2i.ZERO),"One seedling per plot")
	now+=360.
	plot.ripe=1
	builder.sync()
	check(site.stage==3,"Fruit on a mature tree")
	plot.ripe=0
	plot.grow=0.
	builder.sync()
	check(site.stage==2 and site.get_child(0)==mound and site.get_child_count()==2,"Harvest leaves one mature canopy and original plot")
	check(builder.grid.mesh==grid,"Harvest retains grid")
	builder.open("Vehicles","road")
	var end=land.DOCK_ROADS[0]
	var start=end-Vector2i(2,2)
	point_at(start)
	mouse(MOUSE_BUTTON_LEFT)
	check(builder.drag and builder.on_road(start),"Start road")
	point_at(end)
	builder.tick(0.)
	for c in [start+Vector2i.RIGHT,start+Vector2i.RIGHT*2,end+Vector2i.UP,end]:
		check(land.get_at(f,c).get("key")=="road","Continuous road to pier "+str(c))
	check(builder.grid.mesh==grid,"Road retains grid")
	mouse(MOUSE_BUTTON_LEFT,false)
	check(not builder.drag,"Release ends drag")
	var paving=land.get_at(f,end)
	paving.hp=0
	builder.aim()
	check(not builder.ghost.visible and "Repair this road" in builder.aim_hint.text,"Ruined road needs repair before extending")
	paving.hp=paving.max_hp
	mouse(MOUSE_BUTTON_LEFT)
	check(builder.drag,"Drag from intact road")
	survivor.health.apply(8)
	builder.tick(0.)
	check(not builder.drag and "92 HP" in builder.aim_hint.text,"Incoming damage interrupts construction")
	mouse(MOUSE_BUTTON_LEFT)
	builder.open("Land","expand")
	check(not builder.drag,"Switch tools ends drag")
	grid=builder.grid.mesh
	check(builder.purchase(Vector2i(-1,0)),"Buy adjacent parcel")
	check(builder.grid.mesh!=grid,"Acquisition updates boundary")
	check(builder.problem(Vector2i(-1,0))=="Already yours","No duplicate land purchases")
	builder.open("Fleet","schooner")
	builder.open("Vehicles","cart")
	builder.open("Land","repair")
	var warehouse=f.buildings.filter(func(b):return b.key=="warehouse")[0]
	var corner=Vector2i(warehouse.x,warehouse.z)
	warehouse.hp=0
	builder.sync()
	survivor.global_position=land.at(0,corner+Vector2i.ONE)
	check(builder.problem(corner)=="Step outside the footprint" and not builder.purchase(corner),"Cannot rebuild over player")
	survivor.global_position=land.dock(0)
	check(builder.purchase(corner),"Rebuild after leaving ruin")
	plot.hp=5
	f.wood=2
	f.cash=3
	point_at(Vector2i.ZERO)
	check("$4" in builder.aim_hint.text and not builder.purchase(Vector2i.ZERO),"Quote discounted repair when unaffordable")
	check(f.wood==2 and f.cash==3,"Failed repair leaves stock intact")
	f.cash=4
	builder.aim()
	check("$4" in builder.aim_hint.text,"Repair preview reflects materials")
	check(builder.purchase(Vector2i.ZERO),"Repair")
	check(f.wood==0 and f.cash==0 and plot.hp==plot.max_hp,"Repair charges quoted amount")
	builder.open("Land","remove")
	point_at(Vector2i.ZERO)
	mouse(MOUSE_BUTTON_LEFT)
	point_at(end)
	check(builder.confirm==-1,"Looking away cancels demolition")
	f.cash=-1
	check(not builder.purchase(Vector2i.ZERO) and builder.purchase(Vector2i.ZERO),"Confirm removal")
	builder.close()
	await process_frame
	print("Builder errors ",errors)
	quit(errors)
