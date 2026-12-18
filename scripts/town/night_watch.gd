extends Node3D
const Art=preload("res://scripts/town/town_art.gd")
const VL=preload("res://scripts/world/village_layout.gd")
var main
var lamps=Node3D.new()
var glow=StandardMaterial3D.new()
var dirty=true
func setup(game):
	main=game
	add_child(lamps)
	glow.albedo_color=Color("ffdd72")
	glow.emission_enabled=true
	glow.emission=Color("ff9a32")
	glow.emission_energy_multiplier=3.
	main.build_grid.shelter_changed.connect(func():dirty=true)

func dark():
	return main.day.clock.hour()>=20 or main.day.clock.hour()<6

func light_at(host,at:Vector3,radius:float):
	var l=OmniLight3D.new()
	host.add_child(l)
	l.position=at
	l.light_color=Color("ffb957")
	l.light_energy=3.
	l.omni_range=radius
	l.distance_fade_enabled=true
	l.distance_fade_begin=65
	l.distance_fade_length=15
	Art._box(l,Vector3(.17,.28,.17),"ffcd44",Vector3.ZERO).material_override=glow
	return l

func torch(at):
	Art._tube(lamps,.07,.06,1.8,"624329",at+Vector3.UP*.9)
	light_at(lamps,at+Vector3.UP*1.85,10.)

func _process(_dt):
	lamps.visible=main.exploring and dark()
	if not lamps.visible or not dirty: return
	dirty=false
	for n in lamps.get_children(): n.queue_free()
	for at in [VL.PLAZA,VL.FIELD.get_center(),VL.STOREHOUSE,VL.BOULDER,VL.DOCK]:
		torch(main.town_world._on_ground(at+Vector2(2,0)))
	for k in range(3,main.company.competition.markers.size()):
		torch(main.company.competition.markers[k].global_position+Vector3.RIGHT*2)
	torch(main.company.scene.loc(Vector2(3,0)))
	var lit=[]
	for wall in main.build_grid.edges.values():
		if not wall.player_built: continue
		var at=wall.global_position
		if lit.any(func(x):return x.distance_to(at)<5.): continue
		lit.append(at)
		torch(at+wall.global_basis.z*.35)

func lantern(who):
	if not dark(): return
	var lamp=light_at(who,Vector3(.37,1.18,.18),3.)
	lamp.light_energy=1.3
	if who.has_signal("died"): who.died.connect(func(_a): lamp.hide(),CONNECT_ONE_SHOT)

func flare(origin:Vector3,goal:Vector3):
	if not dark(): return
	for side in [-1,1]:
		var p=origin.lerp(goal,.65)+Vector3.RIGHT*6*side
		p.y=main.world.terrain.ground_height(p.x,p.z)+.45
		var light=light_at(self,origin+Vector3.UP,24.)
		light.light_color=Color("ff7553")
		light.light_energy=6
		var t=light.create_tween()
		t.tween_method(func(u):light.position=origin.lerp(p,u)+Vector3.UP*(14*sin(PI*u)),0.,1.,1.6)
		t.tween_interval(50)
		t.tween_property(light,"light_energy",0.,4.)
		t.tween_callback(light.queue_free)
