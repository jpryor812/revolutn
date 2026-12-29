extends SceneTree
const Land=preload("res://scripts/hq/land.gd")
const Catalog=preload("res://scripts/hq/catalog.gd")
var s={"seed":322,"buildings":[],"people":[],"cleared":{}}
var battle=false
var camera
var errors=0
func check(ok,text):
	print("PASS " if ok else "FAIL ",text)
	if not ok:errors+=1

func _initialize():run.call_deferred()
func run():
	var h=Land.new()
	root.add_child(h)
	var start=Time.get_ticks_msec()
	h.setup(self)
	print("HQ terrain ms ",Time.get_ticks_msec()-start," instances ",h.terrain.get_child_count())
	check(h.zone(Vector2.ZERO)=="plain" and h.zone(Vector2(0,77))=="plain" and h.zone(Vector2(0,90))=="water","Coastal town")
	check(h.zone(Vector2(h.river(-230.),-230))=="water","River")
	for v in [Vector2(-130,-50),Vector2(110,0)]:
		var k=h.zone(v)
		check(k in ["rock","forest"],"Resource "+k)
		h.set_cleared(v)
		check(h.zone(v)=="plain","Cleared")
	h.restore()
	check(h.zone(Vector2(110,0))=="plain","Clearing retained")
	for kind in Catalog.ITEMS:
		var id=s.buildings.size()
		s.buildings.append({"id":id,"kind":kind,"x":id%9*20-80,"z":id/9*20-100,"progress":1.,"hp":100})
	for job in h.JOBS:s.people.append({"id":s.people.size(),"status":"active","role":job})
	h.refresh()
	check(h.structures.size()==Catalog.ITEMS.size(),"All kinds placed")
	var version=h.revision
	h.refresh()
	check(h.revision==version,"Unchanged refresh reuses meshes")
	s.buildings[0].progress=.52
	s.buildings[2].hp=0
	h.refresh()
	check(h.revision==version+2,"Only changed structures rebuilt")
	check(h.structures[0].node.find_children("*","Label3D",true,false).size()>0,"Scaffolding")
	check(h.structures[2].node.find_children("*","Label3D",true,false).size()>0,"Ruins")
	s.buildings.append({"id":951,"kind":"dock","x":0,"z":70,"progress":1.,"hp":100})
	h.refresh()
	check(h.ground(Vector2(0,90)).y>.8 and h.ground(Vector2(8,90)).y<0.,"Pier is walkable above the ocean")
	var quay=maxf(.95,h.height_at(Vector2(0,70)))+.15
	check(is_equal_approx(h.ground(Vector2(0,76)).y,quay),"Feet stand on the raised harbour boards")
	check(absf(h.ground(Vector2(0,77.6)).y-(quay+.95)*.5)<.01,"Ramp meets the walking surface")
	s.buildings.pop_back()
	h.refresh()
	check(h.ground(Vector2(0,90)).y<0.,"No invisible pier after dismantling")
	s.buildings.append({"id":952,"kind":"paved","x":192,"z":-480,"progress":1.,"hp":100})
	h.refresh()
	var path=h.structures[952].node
	var points=path.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var conforms=points.size()==9
	for pt in points:
		var world=pt+path.position
		if absf(world.y-h.height_at(Vector2(world.x,world.z))-.07)>.0001:conforms=false
	check(conforms,"Road follows every terrain sample on uneven ground")
	s.buildings.append({"id":953,"kind":"bridge","x":h.river(-230.),"z":-230,"progress":.4,"hp":100})
	h.refresh()
	var crossing=Vector2(h.river(-230.),-230)
	check(h.ground(crossing).y<0,"Bridge awaits builders")
	s.buildings.back().progress=1.
	h.refresh()
	check(h.ground(crossing).y>.8,"Completed bridge supports traffic")
	s.buildings.back().hp=0
	h.refresh()
	check(h.ground(crossing).y<0,"Ruined bridge closes crossing")
	for k in 180:h.frame(.1)
	check(h.bodies.size()==h.JOBS.size(),"Working cast")
	battle=true
	h.frame(.1)
	check(not h.residents.visible,"Battle roster takes over")
	h.queue_free()
	await process_frame
	await process_frame
	print("SUMMARY ",errors," errors")
	quit(errors)
