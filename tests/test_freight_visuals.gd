extends SceneTree
## Headless presentation test using real terrain, cargo clocks, and route nodes.
const Freight=preload("res://scripts/town/freight.gd")
const Town=preload("res://scripts/town/town.gd")
const RL=preload("res://scripts/world/ranch_layout.gd")
var failures=0
func check(ok,label):
	if not ok:failures+=1
	print("PASS " if ok else "FAIL ",label)

func _initialize():
	call_deferred("run")

func run():
	var t=Town.new()
	var terrain=preload("res://scripts/world/ranch_terrain.gd").new()
	var traffic=preload("res://scripts/town/freight_scene.gd").new()
	root.add_child(traffic)
	var cam=Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	traffic.setup({"live":true,"_terrain":terrain,"town":t})
	traffic.set_process(false)
	var farms=t.civic.estates
	for row in [["bay",146,68],["inland",-211,-298],["outer",448,-707]]:
		farms[row[0]]={"name":row[0],"xy":[row[1],row[2]],"distance":600,"capacity":800,"trees":0,"next":360.,"stock":[]}
		t.money=50000
		check(Freight.connect_site(t,row[0]),"Rail link to "+row[0])
	traffic._process(.03)
	var paths=traffic.paths
	var line=paths.segment(t,"","bay")
	var wet=0
	var max_slope=0.
	for j in range(1,line.size()):
		var p=line[j]
		if RL.inland(p.x,p.z)<1.25: wet+=1
		var d=p-line[j-1]
		max_slope=maxf(max_slope,absf(d.y)/maxf(.001,Vector2(d.x,d.z).length()))
	check(wet==0,"Bay freight stays on shore (%d samples at sea)"%wet)
	check(max_slope<.55,"No cliff jumps, peak grade %.2f"%max_slope)
	for outbound in [true,false]:
		var road=paths.road_lane(t,"" if outbound else "bay","bay" if outbound else "")
		var clear=true
		var avoid=true
		for i in road.size():
			var p=road[i]
			if RL.inland(p.x,p.z)<1.1:clear=false
			if p.x>68 and p.distance_to(line[i if outbound else -1-i])<2.2:clear=false
			for cover in [Vector2(71,62),Vector2(119,63),Vector2(143,64)]:
				if absf(p.x-cover.x)<1.95 and absf(p.z-cover.y)<2.46:avoid=false
		check(clear,"Coastal lane clear of sea and tracks")
		check(avoid,"Carts bypass the beach cover")
	var reverse=paths.segment(t,"bay","")
	reverse.reverse()
	check(line==reverse,"Both directions follow the same track")
	check(paths.segment(t,"","outer").size()>340,"Outer freight joins the road network")
	var timer=0
	while paths.pending and timer<100:
		paths.build_nearest(Vector3.ZERO)
		timer+=1
	check(not paths.pending and paths.rails.get_child_count()>5,"Rail sections batch without queue buildup")
	for kind in Freight.RIGS:
		var r={"stops":["bay"],"kind":kind,"cars":3 if kind=="train" else 1,"driver":"chencho","cargo":[],"step":0,"next":t.trade.now()+50.,"duration":100.}
		Freight.routes(t)[kind]=r
		traffic._process(.033)
		var rig=traffic.rigs[kind]
		var expected=4 if kind=="train" else 1
		check(rig.units.size()==expected and rig.units[0].visible,"Assemble "+kind)
		var load=rig.units[1 if kind=="train" else 0].crates.multimesh
		check(load.visible_instance_count==0,kind+" starts unloaded")
		var old=rig.units[0].position
		r.paused=t.trade.now()
		t.minute+=1.
		traffic._process(.033)
		check(rig.units[0].position==old,kind+" paused stays put")
		r.erase("paused")
		r.step=1
		r.cargo=[{"n":Freight.capacity(r)}]
		var before=r.duplicate(true)
		traffic._process(.033)
		check(load.visible_instance_count==load.instance_count and before==r,kind+" full load from unchanged manifest")
		cam.position=Vector3(499,19,-600)
		traffic._process(.033)
		check(not rig.units[0].visible,kind+" culled out of range")
		cam.position=Vector3.ZERO
		if kind=="train":
			t.civic.track.bay.broken=true
			traffic._process(.5)
			check(not rig.units[0].visible,"Broken track halts train")
			t.civic.track.bay.broken=false
			traffic._process(.5)
			check(rig.units[0].visible,"Repair restores train")
		r.driver=""
		traffic._process(.033)
		check(not rig.units[0].visible,kind+" hides when unstaffed")
	# Force several mixed loads to wait for warehouse space at the same time.
	for key in Freight.RIGS:
		var route=Freight.routes(t)[key]
		route.driver="chencho"
		route.next=t.trade.now()
	traffic._process(.03)
	var parked=[]
	var clear=true
	for key in ["pack","small","large","truck"]:
		var body=traffic.rigs[key].units[0]
		for point in parked:
			if body.position.distance_to(point)<5.5: clear=false
		parked.append(body.position)
		if not body.visible: clear=false
	check(clear,"Blocked carts queue without clipping through each other")
	Freight.routes(t).clear()
	traffic._process(.033)
	check(traffic.rigs.is_empty(),"Retiring rigs releases models")
	terrain.free()
	quit(int(failures>0))
