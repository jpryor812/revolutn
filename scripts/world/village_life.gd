extends RefCounted
## Everything alive or blowing about that isn't a villager: hens, dog, donkey, parrots,
## pelicans, gulls, butterflies, washing, flags, bobbing boats. Each kind is one
## MultiMesh moved by village_life.gdshader; only the three boats are moved from here.
const RL := preload("res://scripts/world/ranch_layout.gd")
const VL := preload("res://scripts/world/village_layout.gd")

var v
var boats: Array = []
## How many things move on their own (for tests and the curious).
var count := 0

func build(village: Node3D) -> void:
	v = village
	v._load_kit("animal_kit")
	var hens: Array = []
	for q in [[-23.6, -13.2, .9], [-22.4, -11.8, .7], [-24.6, -11.6, .6], [-21.6, -13.6, .8], [-17.0, 4.6, .6], [-11.6, 7.4, .7], [-10.0, 24.4, .8], [17.0, 49.6, .7], [18.4, 50.2, .5], [-20.8, 1.2, .7]]:
		hens.append([on(q[0], q[1]), q[0] * 2.0, q[2], .28 / q[2]])
	_herd("hen", hens, {"head": Vector3(0, .28, .14), "head_amp": 1.35, "look": .5, "pause_": 1.0, "stop_go": 1.4})
	_herd("rooster", [[on(-25.6, -13.6) + Vector3(0, 1.62, 0), .4, 0.0, 0.0], [on(19.6, 51.8), 1.0, .9, .3]], {"head": Vector3(0, .28, .14), "head_amp": -.35, "look": .9, "stop_go": 1.0})
	_herd("dog", [[on(-18.0, 34.9), 2.1, 0.0, 0.0], [on(-16.9, 55.0) + Vector3(0, .5, 0), .3, 0.0, 0.0]], {"breathe": .035, "head": Vector3(.02, .1, .2), "head_amp": -.10})
	_herd("donkey", [[on(VL.DONKEY.x + .5, VL.DONKEY.y + .1), 1.5, 0.0, 0.0]], {"head": Vector3(0, 1.05, .42), "head_amp": .42, "look": .28, "tail": Vector3(0, 1.05, -.56), "tail_amp": .6, "breathe": .012}, [atan2(5.6, -3.2)])
	var well := on(0, 39)
	_herd("parrot", [[on(-24.5, 60.5) + Vector3(1.6, 4.6, 1.2), .5, 0.0, 0.0], [on(6.5, 32.5) + Vector3(0, 2.75, 0), 2.6, 0.0, 0.0], [on(27.6, 30.4) + Vector3(0, 3.6, 0), 1.2, 0.0, 0.0]], {"head": Vector3(0, .22, .02), "head_amp": .7, "look": 1.1, "breathe": .03})
	_herd("parrot_green", [[on(-24.5, 60.5) + Vector3(1.0, 4.7, 1.9), 1.5, 0.0, 0.0], [on(-4.6, 26.2) + Vector3(0, 2.7, 0), .2, 0.0, 0.0], [on(-20.9, 28.8) + Vector3(0, 1.86, 0), .9, 0.0, 0.0]], {"head": Vector3(0, .22, .02), "head_amp": .6, "look": 1.2, "breathe": .03})
	var pier := RL.to_world(Vector2(v.PIER_X, v.PIER_START))
	var posts: Array = []
	for q in [[-2.55, 4.2, 1.9], [2.55, 10.6, .8], [-2.55, 17.0, 2.5]]:
		posts.append([Vector3(pier.x + q[0], v.DECK + .78, pier.y + q[1]), q[2], 0.0, 0.0])
	posts.append([on(-19.0, 105.5), -.6, 0.0, 0.0])
	_herd("pelican", posts, {"head": Vector3(0, .48, .16), "head_amp": .45, "look": .5, "wing": Vector3(0, .44, 0), "wing_amp": .05, "wing_rate": 1.1, "breathe": .02})
	var gulls: Array = []
	var ship := RL.to_world(VL.SHIP)
	for i in 9:
		gulls.append([Vector3(ship.x - 8.0 + i * 2.6, 9.5 + fmod(i * 2.7, 7.0), ship.y - 4.0 + fmod(i * 5.3, 9.0)), i * .63, 6.0 + fmod(i * 3.7, 11.0), .34 - .015 * i, .6])
	_herd("gull", gulls, {"wing": Vector3(0, .03, 0), "wing_amp": .55, "wing_rate": 8.0, "glide": 1.0, "bank": .38, "look": 0.0})
	_herd("macaw_fly", [[on(-12, 8) + Vector3(0, 12, 0), .1, 26.0, .22, .8], [on(-12, 8) + Vector3(0, 12.6, 0), .16, 25.0, .22, .8], [on(10, -60) + Vector3(0, 13, 0), .6, 24.0, .24, 1.0], [on(14, 62) + Vector3(0, 15, 0), .35, 22.0, .2, 1.0]], {"wing": Vector3(0, .02, 0), "wing_amp": .8, "wing_rate": 11.0, "glide": .2, "bank": .25})
	var flies: Array = []
	var r := RandomNumberGenerator.new()
	r.seed = 12
	for c: Vector2 in [Vector2(1.6, 34.6), Vector2(-14.2, 9.0), Vector2(-14.2, -6.8), Vector2(-21.4, 31.0), Vector2(22, 28.6), Vector2(-8.4, 36.2), Vector2(3.2, 97.2), Vector2(-27, 1.6)]:
		for k in 3:
			flies.append([on(c.x + r.randf_range(-1.5, 1.5), c.y + r.randf_range(-1.5, 1.5)) + Vector3(0, r.randf_range(.8, 1.5), 0), r.randf(), r.randf_range(.5, 1.3), r.randf_range(.7, 1.3), .25])
	_herd("butterfly", flies, {"wing_amp": 1.1, "wing_rate": 15.0, "glide": .4, "stop_go": 1.2, "paint_by_phase": true}, [], 45.0, 1.7)
	_wash()
	_flags()
	v._smoke(v, on(-23.1, -9.6) + Vector3(0, 2.1, 0), .42, 14)
	count += 1
	for q in [["dugout_c", Vector2(-9.4, 124.6), .5], ["dugout_a", Vector2(-15.8, 129.6), -.5], ["dugout_b", Vector2(17.4, 122.4), 2.2]]:
		var w := RL.to_world(q[1])
		var b: MeshInstance3D = v._place(q[0], Vector3(w.x, RL.SEA - .12, w.y), q[2], 260.0)
		v._solid(b, Vector3(0, .25, 0), Vector3(.9, .5, 4.4))
		boats.append([b, b.position, q[2], q[1].x])
		count += 1

func on(x: float, z: float) -> Vector3:
	return v._ground(Vector2(x, z))

## `who`: [place, phase (also its heading when it stands still), stroll radius, speed, bob]
func _herd(id: String, who: Array, how: Dictionary, yaws := [], reach := 0.0, size := 1.0) -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://assets/shaders/village_life.gdshader")
	for key in how:
		m.set_shader_parameter(key, how[key])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = v._kit[id]
	mm.instance_count = who.size()
	for i in who.size():
		var q: Array = who[i]
		var yaw: float = yaws[i] if i < yaws.size() else q[1]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), q[0]))
		mm.set_instance_custom_data(i, Color(fposmod(q[1] * .37 + i * .618, 1.0), q[2], q[3], q[4] if q.size() > 4 else 0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = id.to_pascal_case() + "Herd"
	mmi.multimesh = mm
	mmi.material_override = m
	mmi.extra_cull_margin = 30.0
	if reach > 0.0:
		mmi.visibility_range_end = reach
	v.add_child(mmi)
	count += who.size()

func _wash() -> void:
	var post := Transform3D(Basis(Vector3.UP, .08), on(-25.4, 17.0))
	var lines := {"wash_sheet": [[-1.7, -.2], [.9, .2]], "wash_stripe": [[-.3, -.2], [-1.7, .2]], "wash_dress": [[.75, -.2], [1.9, .2]], "wash_shirt": [[1.65, -.2], [-.75, .2]], "wash_long": [[2.2, -.2], [-.1, .2]]}
	for id in lines:
		var at: Array = []
		for q in lines[id]:
			var sag: float = 2.06 - .12 * cos(q[0] / 2.6 * PI * .5)
			at.append([post * Vector3(q[0], sag, q[1]), q[0], 0.0, 0.0])
		_herd(id, at, {"cloth": 1}, [.08, .08])

func _flags() -> void:
	var pier := RL.to_world(Vector2(v.PIER_X, v.PIER_START))
	_herd("company_flag", [[Vector3(pier.x - 6.2, v.DECK, pier.y + 19.2), 0.0, 0.0, 0.0], [on(6.4, 82.4), .4, 0.0, 0.0]], {"cloth": 2}, [2.1, 2.3])

func tick(time: float) -> void:
	for q in boats:
		var b: Node3D = q[0]
		var s: float = time + q[3]
		b.position.y = q[1].y + .06 * sin(s * .9)
		b.rotation = Vector3(.025 * sin(s * .8 + 1.0), q[2] + .05 * sin(s * .21), .05 * sin(s * 1.15))
