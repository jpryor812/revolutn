extends SceneTree
const Build=preload("res://scripts/hq/build.gd")
const Land=preload("res://scripts/hq/land.gd")
var land=Land.new()
var build=Build.new()
var s={"seed":205,"next_id":1,"wood":50,"metal":30,"stone":60,"cash":1500,"expenses":0,"revenue":0,"level":1,"built":0,"clearing":[],"cleared":{},"people":[],"buildings":[],"varieties":["Gros Michel"]}
var errors=0
var xp=0
var uid=0
var third=false
var pitch=0.
var page=""
var labor={"builder":[1]}
var economy
var completed=[]
func complete_upgrade(id):completed.append(id)
var battle=false
var camera
var combat
var cursor=Vector2.ZERO

func check(ok,label):
	print("PASS " if ok else "FAIL ",label)
	if not ok:errors+=1

func pay(n):
	s.cash-=n
	s.expenses+=n

func reward(key,n):
	s[key]+=n

func workers(role):return labor[role]
func sites(k):return s.buildings.filter(func(b):return b.progress==1 and b.hp>0 and b.kind==k)
func power(role):return labor[role].reduce(func(a,b):return a+b,0)
func note(_text):pass
func earn(n):xp+=n
func frozen():return false
func close_page():pass
func aim_point(_event_position=null):return land.ground(cursor)
func pos(b):return Vector2(b.x,b.z)
func place(k,p,progress):
	uid+=1
	s.next_id=uid+1
	var b={"kind":k,"x":p.x,"z":p.y,"progress":progress,"hp":100,"id":uid}
	s.buildings.append(b)
	return b

func click(left,down):
	var event=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT if left else MOUSE_BUTTON_RIGHT
	event.pressed=down
	build.input(event)

func _initialize():run.call_deferred()
func run():
	economy=self
	root.add_child(land)
	root.add_child(build)
	land.setup(self)
	build.setup(self)
	s.prepaid=4.
	check(build.time_left(21.)=="1 Week Left" and build.time_left(22.)=="2 Weeks Left" and build.duration(22.)=="2 wk","Completion estimates count hours already used before the raid")
	s.prepaid=0.
	build.choose("dirt")
	cursor=Vector2(-8,4)
	click(true,true)
	cursor=Vector2(8,4)
	click(true,false)
	check(s.cash==1485 and s.buildings.size()==5,"Drag places five paid tiles")
	check(not build.commit([Vector2(8,4),Vector2(12,4)]) and s.cash==1485,"Failed stroke does not charge anything")
	build.tick(5.)
	check(sites("dirt").size()==5,"Crew finishes ordered work")
	build.choose("gravel")
	check(not build.commit([cursor]),"Locked upgrades rejected")
	s.level=7
	var saved=s.buildings.back()
	build.commit([cursor])
	var upgrade=s.buildings.back()
	build.scrap(upgrade)
	check(s.buildings.back()==saved and s.cash==1485 and s.stone==60,"Cancelled upgrade restores the original road and charges")
	build.scrap(upgrade)
	check(s.cash==1485,"Cannot double refund")
	build.choose("rail")
	build.dragging=true
	build.origin=Vector2(0,16)
	var path=build.path(Vector2(12,16))
	check(path.size()==4 and build.turn==1,"Horizontal rails align to stroke")
	build.path(Vector2(0,32))
	check(build.turn==0,"Vertical rails align to stroke")
	build.choose("wall")
	build.dragging=true
	build.origin=Vector2(-32,16)
	path=build.path(Vector2(-32,24))
	check(build.turn==1 and build.commit(path),"Vertical wall fits its own footprint")
	var old_xp=xp
	build.tick(10.)
	check(sites("wall").size()==5 and xp==old_xp+5,"Wall line completed")
	var wall=s.buildings.back()
	build.scrap(wall)
	build.commit([Vector2(-32,24)])
	build.tick(3.)
	check(xp==old_xp+5,"Replacing the same wall grants no XP")
	build.choose("clear")
	var forest=Vector2(-80,20)
	var rock=Vector2(50,10)
	check(land.zone(forest)=="forest" and land.zone(rock)=="rock","Clearable timber and boulders next to founding land")
	var tree=build.clearing_task(forest)
	var ore=build.clearing_task(rock)
	check(tree.left>=20. and tree.left<=60. and tree.yield_goods.wood>=100 and tree.yield_goods.wood<=300,"Clearing density sets weeks and resource yield")
	cursor=forest
	build.frame(.1)
	check(build.message.contains(str(tree.yield_goods.wood)+" wood") and build.message.contains(build.duration(tree.left)),"Preview before the order quotes time and yield")
	check(build.commit([forest,rock]),"Builders accept forest and boulder clearing")
	check(not build.commit([rock]),"Clearing queued just once")
	build.update_timers()
	check(build.clearing_tags.size()==2 and build.clearing_tags[rock].text.ends_with(build.duration(tree.left+ore.left)),"Rock clearing ETA includes earlier tree clearing")
	check(land.patch_counts.values().has(1) and land.patch_counts.values().has(3),"Single large resources and clusters coexist")
	labor.builder=[]
	var metal=s.metal
	var wood=s.wood
	var stone=s.stone
	build.tick(999.)
	check(s.wood==wood and s.metal==metal and s.clearing.size()==2,"Clearing waits for a builder")
	labor.builder=[1]
	var prior=s.cash
	var bill={"cash":40,"wood":0,"metal":0,"stone":0}
	check(build.queue_upgrade("test","Repair axles",bill,8.) and is_equal_approx(build.upgrade_eta("test"),8./1.05),"Equipment upgrade reserves builder time")
	check(not build.queue_upgrade("test","Repair axles",bill,8.) and s.cash==prior-40,"Do not charge twice for pending work")
	build.tick(8./1.05)
	check(completed==["test"] and s.clearing.front().left==tree.left,"Builders work on only one project at a time")
	build.tick(tree.left)
	check(s.wood==wood+tree.yield_goods.wood and s.metal==metal and s.clearing.size()==1,"First clearing only grants the material quoted")
	build.tick(ore.left)
	check(s.metal==metal+ore.yield_goods.metal and s.stone==stone+ore.yield_goods.stone and land.zone(rock)=="plain","Ore credited and land cleared")
	build.choose("small_warehouse")
	var existing=place("warehouse",Vector2(-21,37),1.)
	check(build.C.ITEMS.small_warehouse.cash==250 and build.C.ITEMS.warehouse.cash==450 and build.C.ITEMS.depot.cash==480,"All three warehouse prices doubled")
	var regular=s.cash
	check(build.commit([Vector2(-10,18)]) and s.cash==regular-250 and s.buildings.back().progress==0.,"Second warehouse fits on open ground at normal cost")
	var order=s.buildings.back()
	build.set_instant(true)
	wood=s.wood
	labor.builder=[]
	check(build.commit([rock]) and sites("small_warehouse").size()==1 and s.cash==regular-1250 and s.wood==wood-12,"Rush a warehouse for 4x money with unchanged materials and no builders")
	check(order.progress==0. and not build.can_afford(build.C.ITEMS.small_warehouse,1),"Rush leaves the earlier queue untouched and checks the full price")
	build.set_instant(false)
	labor.builder=[1]
	build.scrap(order)
	build.scrap(s.buildings.back())
	s.buildings.erase(existing)
	var home=place("cottage",Vector2(35,32),1.)
	home.hp=0
	var cash=s.cash
	land.refresh()
	build.repair(home)
	build.tick(2.)
	check(home.progress>0 and home.progress<1 and s.cash==cash-24,"Repair costs 40% and takes time")
	build.scrap(home)
	check(s.cash==cash and home.progress==1 and home.hp==0 and s.buildings.has(home),"Cancel repair restores ruins and refunds only the repair bill")
	build.repair(home)
	labor.builder=[]
	build.tick(20.)
	check(home.progress==0,"Unstaffed orders wait")
	labor.builder=[1,3]
	check(is_equal_approx(build.rate("builder"),1.2),"5% per combined builder level")
	build.tick(5.)
	check(home.progress==1 and home.hp==100,"Skilled builders combine labor")
	build.choose("farm")
	build.variety="Cavendish"
	check(not build.commit([Vector2(-52,18)]),"No unresearched trees")
	s.varieties.append("Cavendish")
	place("nursery",Vector2(-32,-20),1.)
	check(build.problem([Vector2(0,-24)]).contains("Too steep"),"Steep approach rejects grove placement")
	check(build.work_hours("farm")==9. and build.commit([Vector2(-52,18)]),"Nursery reduces planting time by one quarter")
	build.tick(7.5)
	check(sites("farm")[0].strain=="Cavendish","Grove carries selected variety")
	build.choose("shipyard")
	check(build.problem([Vector2.ZERO])!="" and build.problem([Vector2(0,68)])=="","Shipyard requires the coast")
	var count=s.buildings.size()
	build.choose("cottage")
	cursor=Vector2(40,10)
	build.frame(.1)
	check(build.preview and build.preview.visible and build.corners.size()==4 and s.buildings.size()==count,"Overhead model and precise footprint without construction")
	build.turn=1
	build.frame(.1)
	check(is_equal_approx(build.preview.rotation.y,PI*.5),"Preview rotation follows the plan")
	build.cancel()
	check(not build.preview and not build.outline.visible,"Cancel removes model and outline")
	third=true
	build.choose("barricade")
	cursor=Vector2(10,42)
	build.frame(.1)
	check(pitch<=-.32 and build.preview and build.preview.visible and build.preview.find_children("*","GeometryInstance3D",true,false).any(func(node):return node.material_override and node.material_override.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA),"Third-person placement preview")
	click(false,true)
	check(build.selected=="" and not build.preview,"Right click finishes construction")
	build.queue_free()
	land.queue_free()
	await process_frame
	print("SUMMARY ",errors," errors")
	quit(errors)
