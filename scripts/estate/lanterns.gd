extends RefCounted
## Village watch lights are visual markers. They have no collision or AI hooks.
const VL = preload("res://scripts/world/village_layout.gd")
const Art = preload("res://scripts/town/town_art.gd")
const AMBER = Color("ffb95f")
const RED = Color("ff4d2c")
var lamps = []

func setup(main):
	for side in [-1,1]:
		add(main,VL.BOULDER+Vector2(side*5-3,3), "road")
		add(main,VL.GATE+Vector2(side*4,0), "dock")
		add(main,VL.PLAZA+Vector2(side*12,0), "forest")
	add(main,VL.PLAZA+Vector2(2,1),"flag")

func add(main,at,route):
	var root = Node3D.new()
	main.town_world.add_child(root)
	root.global_position = main.town_world._on_ground(at)
	if route!="flag":
		Art._tube(root,.115,.075,3.3,"684026",Vector3.UP*1.65)
		Art._tube(root,.22,.16,.48,"42383a",Vector3.UP*.24)
		Art._tube(root,.17,.17,.12,"c38b39",Vector3.UP*3.24)
	else:
		# Hang this lantern from the existing flagpole.
		Art._box(root,Vector3(.64,.08,.09),"63432f",Vector3(.28,3.96,0))
	var x = .54 if route=="flag" else 0.
	var glass = Art._tube(root,.18,.21,.46,"fff0cb",Vector3(x,3.56,0))
	var material = StandardMaterial3D.new()
	material.emission_enabled=true
	glass.material_override=material
	Art._tube(root,.25,.25,.08,"473b35",Vector3(x,3.32,0))
	Art._tube(root,.32,.08,.18,"473b35",Vector3(x,3.87,0))
	for i in 4:
		var corner = Vector3(.14,0,.14).rotated(Vector3.UP,i*PI*.5)
		Art._tube(root,.022,.022,.46,"63432f",glass.position+corner)
	var light = OmniLight3D.new()
	light.position = glass.position
	light.omni_range = 11.
	light.light_energy = 0.
	light.omni_attenuation = .65
	root.add_child(light)
	lamps.append({"route":route,"light":light,"glass":material})

# Called after the shared sky has set the current moonlight and ambient values.
func update(main,daylight):
	var night = 1.-daylight
	var env = main.world_environment.environment
	main.sun.light_energy *= lerpf(.62,1.,daylight)
	env.ambient_light_energy *= lerpf(.53,1.,daylight)
	var hot = ""
	if main.town_world.raid.active:
		hot = main.town_world.town.threat
	elif main.day.warned:
		hot = main.day.approach(main.day.clock.day)
	var routes=main.estate.fronts(main.day.clock.day) if hot!="" and main.town_world.town.civic.has("estate") else [hot]
	for lamp in lamps:
		var alert = lamp.route in routes or (lamp.route=="flag" and main.company.front.state.sites.port.hold>0.)
		var hue = RED if alert else AMBER
		lamp.glass.albedo_color = hue if alert else Color("ffedcb")
		lamp.glass.emission = hue
		lamp.glass.emission_energy_multiplier = 3. if alert else night*1.7
		lamp.light.light_color = hue
		lamp.light.light_energy = 5. if alert else night*3.2
