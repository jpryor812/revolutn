extends RefCounted
## Light by the hour, off the game's clock: pink fresh dawn, bright turquoise day, honey
## afternoon, sunset over the western hills, moonlit night. Rows blend into each other.
var sky: ProceduralSkyMaterial
var env: Environment
var sun: DirectionalLight3D
var clock: Node
var clouds: ShaderMaterial
var water: ShaderMaterial
var land: Node

## hour, sky top, horizon, sun colour, sun energy, ambient colour, ambient energy,
## fog colour, fog density, cloud light, cloud shade, saturation
const DAY := [
	[0.0, "0a1a3c", "3d6090", "9fc4ff", .95, "90b6ed", .94, "2c4a78", .0011, "5670a0", "16264a", .98],
	[4.9, "122650", "4f6594", "9fc4ff", .70, "90b6ed", .90, "3a5280", .0013, "56688c", "1a2744", .98],
	[5.8, "4a6ea8", "f0a695", "ffb08a", .34, "a0aee4", .46, "b9a4b6", .0016, "ffc3ae", "7a7ba4", .98],
	[6.5, "4f9fe0", "ffe3cc", "ffd09a", 1.65, "a9c4ee", .62, "d8e0f2", .00060, "fff0e2", "a4a8d0", 1.00],
	[8.2, "2f82d4", "c4e4f4", "ffe6bc", 1.85, "aac4ee", .64, "b4d2ee", .00052, "fffdf6", "a2b8da", .98],
	[12.0, "1f72cc", "b4dcf4", "fff0d2", 2.05, "aac4ea", .70, "a4c8ee", .00046, "ffffff", "a4bcde", .96],
	[15.5, "2878cc", "c2e0f2", "ffe4b4", 2.00, "a8bcee", .68, "b0cbec", .00050, "fffaf0", "a6b6d8", .97],
	[17.4, "3f82c8", "f3dcc8", "ffc47c", 2.25, "a6a8ea", .76, "b9b0dc", .00050, "ffe6c4", "a094be", 1.00],
	[18.7, "4a68ae", "ffb27c", "ff9c50", 2.10, "a89ee0", .74, "c79cb8", .00055, "ffbe86", "8a6c98", 1.02],
	[19.5, "43407f", "f27a5c", "ff7a48", .34, "8f8ad8", .70, "9a6a98", .0012, "f08a78", "5c4272", 1.02],
	[20.3, "241f54", "8f5f92", "b6afff", .40, "8488dc", .74, "504480", .0013, "8a5f88", "2b2350", 1.00],
	[21.4, "0a1a3c", "3d6090", "9fc4ff", .95, "90b6ed", .94, "2c4a78", .0011, "5670a0", "16264a", .98],
	[24.0, "0a1a3c", "3d6090", "9fc4ff", .95, "90b6ed", .94, "2c4a78", .0011, "5670a0", "16264a", .98],
]
const DAWN := 5.6
const DUSK := preload("res://scripts/core/game_clock.gd").DUSK

func setup(game: Node3D) -> void:
	clock = game.day.clock
	env = game.world_environment.environment
	sun = game.sun
	sky = env.sky.sky_material
	sky.sky_cover = null
	clouds = ShaderMaterial.new()
	clouds.shader = preload("res://assets/shaders/ranch_sky.gdshader")
	clouds.set_shader_parameter("weather", preload("res://assets/models/ranch/weather.res"))
	clouds.render_priority = -104
	var layer := MeshInstance3D.new()
	layer.name = "TradeWindClouds"
	var quad := QuadMesh.new()
	quad.size = Vector2(2., 2.)
	layer.mesh = quad
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.material_override = clouds
	layer.custom_aabb = AABB(Vector3.ONE * -2500., Vector3.ONE * 5000.)
	game.world.add_child(layer)

func apply() -> void:
	show_hour(fposmod(clock.hour(), 24.0))

func show_hour(h: float) -> void:
	var i := 0
	while i < DAY.size() - 2 and h >= float(DAY[i + 1][0]):
		i += 1
	var a: Array = DAY[i]
	var b: Array = DAY[i + 1]
	var t := smoothstep(float(a[0]), float(b[0]), h)
	var c := func(k: int) -> Color: return Color(a[k]).lerp(Color(b[k]), t)
	var f := func(k: int) -> float: return lerpf(a[k], b[k], t)
	var day := h > DAWN and h < DUSK
	if day:
		var along := (h - DAWN) / (DUSK - DAWN)
		var up := 11.0 + 42.0 * pow(sin(PI * along), .9)
		# East over the sea side to west. Moved in small steps so shadows don't crawl.
		var turn := rad_to_deg(atan2(cos(PI * along), maxf(sin(PI * along), .18)))
		sun.rotation_degrees = Vector3(-snappedf(up, .2), snappedf(turn, .2), 0)
	else:
		sun.rotation_degrees = Vector3(-46, -52, 0)
	# Sun and moon trade places in a dip of near darkness, so shadows never jump.
	var swap := minf(absf(h - DAWN), absf(h - DUSK))
	sun.light_energy = f.call(4) * smoothstep(0.0, .3, swap)
	sun.light_color = c.call(3)
	sky.sky_top_color = c.call(1)
	sky.sky_horizon_color = c.call(2)
	sky.ground_horizon_color = c.call(2)
	sky.ground_bottom_color = (c.call(2) as Color).lerp(c.call(1), .5)
	sky.sky_curve = .16
	# Cross-fade exposure independently of the instantaneous sun/moon swap.
	var daylight := smoothstep(DAWN-.45,DAWN+.45,h)*(1.-smoothstep(DUSK-.45,DUSK+.45,h))
	sky.sky_energy_multiplier = lerpf(.72,.86,daylight)
	sky.sun_angle_max = 14.0
	sky.sun_curve = .1
	env.ambient_light_sky_contribution = .35
	env.ambient_light_color = c.call(5)
	env.ambient_light_energy = f.call(6) * 1.25
	env.fog_light_color = c.call(7)
	env.fog_light_energy = 1.0 + .35 * daylight
	env.fog_density = f.call(8)
	env.fog_sky_affect = .12
	env.fog_aerial_perspective = .22
	env.adjustment_saturation = f.call(11)
	# Eyes adjust: a little more exposure when the sun is low.
	var high_sun := smoothstep(10.,44.,-sun.rotation_degrees.x) if day else 0.
	env.tonemap_exposure = lerpf(.80,1.04,daylight) - .17*high_sun
	env.adjustment_contrast = 1.04
	clouds.set_shader_parameter("to_sun", sun.global_basis.z)
	if water == null:
		var sea := clock.get_tree().get_first_node_in_group("village_water") as MeshInstance3D
		if sea:
			water = sea.material_override
	if water:
		water.set_shader_parameter("to_sun", sun.global_basis.z)
		water.set_shader_parameter("sun_colour", sun.light_color * (sun.light_energy if day else sun.light_energy * .8))
	var village: Node3D = clock.get_tree().get_first_node_in_group("village")
	if village:
		village.beams.set_shader_parameter("to_sun", sun.global_basis.z)
		village.beams.set_shader_parameter("colour", sun.light_color)
		village.beams.set_shader_parameter("level", smoothstep(.4, 1.4, sun.light_energy) * float(day))
	clouds.set_shader_parameter("amber", smoothstep(16.6, 18.6, h) * (1. - smoothstep(19.4, 20.2, h)) + smoothstep(5.2, 6.2, h) * (1. - smoothstep(6.8, 8., h)))
	clouds.set_shader_parameter("night", clampf(smoothstep(20.1, 21.4, h) + 1. - smoothstep(4.6, 5.6, h), 0., 1.))
	clouds.set_shader_parameter("daylight", c.call(9))
	clouds.set_shader_parameter("shade", c.call(10))
