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
var labor={"builder":[1],"lumberjack":[2],"miner":[1]}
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
func aim_point():return land.ground(cursor)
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
	root.add_child(land)
	root.add_child(build)
	land.setup(self)
	build.setup(self)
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
	check(build.commit([Vector2(-130,-50),Vector2(110,0)]),"Queue both clearing crews")
	check(not build.commit([Vector2(-130,-50)]),"Clearing queued just once")
	labor.miner=[]
	var metal=s.metal
	var wood=s.wood
	build.tick(15.)
	check(s.wood==wood+24 and s.metal==metal and s.clearing.size()==1,"No miner means no ore")
	labor.miner=[1]
	build.tick(12.)
	check(s.metal==metal+5 and land.zone(Vector2(-130,-50))=="plain","Ore credited and land cleared")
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
	build.tick(2.)
	check(home.progress==1 and home.hp==100,"Skilled builders combine labor")
	build.choose("farm")
	build.variety="Cavendish"
	check(not build.commit([Vector2(-52,-24)]),"No unresearched trees")
	s.varieties.append("Cavendish")
	place("nursery",Vector2(-32,-20),1.)
	check(build.problem([Vector2(0,-24)]).contains("Too steep"),"Steep approach rejects grove placement")
	check(build.work_hours("farm")==9. and build.commit([Vector2(-52,-24)]),"Nursery reduces planting time by one quarter")
	build.tick(4.)
	check(sites("farm")[0].strain=="Cavendish","Grove carries selected variety")
	build.choose("shipyard")
	check(build.problem([Vector2.ZERO])!="" and build.problem([Vector2(0,68)])=="","Shipyard requires the coast")
	var count=s.buildings.size()
	build.choose("cottage")
	cursor=Vector2(45,36)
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
	check(pitch<=-.32 and build.ghosts[0].visible,"Third-person placement preview")
	click(false,true)
	check(build.selected=="" and not build.ghosts[0].visible,"Right click finishes construction")
	build.queue_free()
	land.queue_free()
	await process_frame
	print("SUMMARY ",errors," errors")
	quit(errors)
