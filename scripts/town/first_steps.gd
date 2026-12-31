extends Node3D
const VL=preload("res://scripts/world/village_layout.gd")
const Art=preload("res://scripts/town/town_art.gd")
const Body=preload("res://scripts/build/buildable.gd")
const Catalog=preload("res://scripts/build/piece_catalog.gd")
const Guest=preload("res://scripts/town/bystander.gd")
var game:Node
var frontage=preload("res://scripts/town/office_front.gd").new()
var family:=Node3D.new()
var lot:=Node3D.new()
var rings:Dictionary={}
var timer:=0.
var glow:=StandardMaterial3D.new()
var sign:Label3D
var work:Label3D
var lit:Array=[]
const BENCH:=Vector2(4.9,37.2)

func label(parent:Node3D,at:Vector3,words:String) -> Label3D:
	var l:=Label3D.new()
	parent.add_child(l)
	l.global_position=at
	l.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	l.text=words
	l.font_size=36
	l.outline_size=10
	l.modulate=Color("79ff96")
	l.visibility_range_end=55.
	l.pixel_size=.007
	return l

func setup(owner_game:Node) -> void:
	game=owner_game
	add_child(frontage)
	add_child(family)
	add_child(lot)
	glow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color=Color("48ff76")
	var rock:Node3D=game.works.site(VL.BOULDER,self)
	game.works.solid(rock,Vector3(2.7,1.22,1.65))
	# Keep the three stones inside the original cover silhouette. The flat face
	# and the two broken shoulders use the same geology as the pass.
	var land = game.world._terrain
	for spec in [
			[1,Vector3(-.83,.30,0),Vector3(.78,.59,.83),-.38],
			[0,Vector3(0,.41,0),Vector3(.96,.72,.86),.18],
			[2,Vector3(.87,.31,0),Vector3(.72,.54,.86),.65],
			[2,Vector3(-.85,.08,.74),Vector3(.35,.22,.28),1.28],
			[0,Vector3(.55,.05,-.81),Vector3(.43,.23,.24),.35]]:
		var stone := MeshInstance3D.new()
		stone.mesh = land.WORN[spec[0]]
		stone.material_override = land.stone_material
		stone.transform = Transform3D(Basis(Vector3.UP,spec[3]).scaled(spec[2]),spec[1])
		rock.add_child(stone)
	sign=label(rock,rock.global_position+Vector3.UP*2.2,"X   •   COVER")
	work=label(self,game.world._on_ground(VL.CHAPEL+Vector2(6,0))+Vector3.UP*3.8,"")
	# Nico and Nena sit on the plaza bench with what they saved from the fire.
	var bench_yaw:=PI+.5
	var along:=Vector2(cos(bench_yaw),-sin(bench_yaw))
	for i in 2:
		var guest:=Guest.new()
		family.add_child(guest)
		var p:Dictionary=game.town.person(["nico","nena"][i])
		var at:Vector3=game.world._on_ground(BENCH+along*(i*.78-.39)+Vector2(sin(bench_yaw),cos(bench_yaw))*.065)
		at.y=game.world._on_ground(BENCH).y+.015
		guest.setup(p.name,p.art,p.tint,at,bench_yaw,game.player)
		guest.seated=true
		guest.rig.play_gesture("sit",true)
		var bag:=Art._box(family,Vector3(.65,.5,.32),"a45a32",game.world._on_ground(BENCH+along*(i*2.6-1.3))+Vector3(0,.25,0))
		for x in [-.2,.2]: Art._box(bag,Vector3(.06,.52,.34),"ffcb76",Vector3.RIGHT*x)
		Art._box(bag,Vector3(.22,.09,.09),"533923",Vector3.UP*.29)
	var center:Vector3=game.world._on_ground(VL.LOT)
	label(lot,center+Vector3.UP*3.4,"OPEN PLOT   •   B   •   VILLAGE COTTAGE   •   CLICK TO PLACE")
	for i in 4:
		var edge:=Art._box(lot,Vector3(10,.06,.09),"59f67c",center+Vector3.UP*.07+Vector3.BACK.rotated(Vector3.UP,i*PI/2)*5.)
		edge.rotation.y=i*PI/2
		edge.material_override=glow
	family.hide()
	lot.hide()

func _process(dt:float) -> void:
	timer-=dt
	if timer>0: return
	timer=.2
	frontage.update_front(game)
	var t:RefCounted=game.town
	var c:Dictionary=t.civic
	var request:String=game.current()
	game.main.world.village.field_size(t.capacity())
	sign.visible=c.accepted and not game.main.story.has("raid_1")
	family.visible=c.get("bay","home")=="home" and game.main.story.has("raid_1") and not game.quests.done("alcazar")
	if family.visible and c.has("bay"):
		for i in 2:family.get_child(i*2).label.text=game.town.person(["nico","nena"][i]).name
	lot.visible=request=="alcazar" and game.quests.heard("alcazar") and not game.quests._house_ready()
	var left:=ceili(c.get("repair_until",0.)-t.day*1440.-t.minute)
	work.text="Building church   %dh %02dm"%[left/60,left%60] if left>0 else ""
	if game.main.story.has("raid_1") and not c.projects.has("church"): work.text="E • Build church  $180"
	if left<=0 and c.has("repair_until"):
		c.erase("repair_until")
		game.works.refresh()
		game.quests.finish("remedios")
		game.world.nav.rescan()
	for q in t.plots:
		var show_ring:bool=game.world.carried>0 and t.plot_owned and t.plants().size()+t.suckers<t.capacity() and t.available(q.i)
		if show_ring and not rings.has(q.i):
			var ring:=MeshInstance3D.new()
			var torus:=TorusMesh.new()
			torus.outer_radius=.95
			torus.inner_radius=.82
			ring.mesh=torus
			ring.material_override=glow
			add_child(ring)
			ring.global_position=game.world._on_ground(q.pos)+Vector3.UP*.13
			rings[q.i]=ring
		if rings.has(q.i): rings[q.i].visible=show_ring
