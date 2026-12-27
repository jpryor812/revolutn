extends RefCounted
## Poses only. The town owns every task and crate. The rig calls apply before
## dressing the face, hat and sleeves so they follow the same frame as the hands.
const Art = preload("res://scripts/town/town_art.gd")
const Bake = preload("res://scripts/build/component_mesh.gd")
const REST := Vector3(0, .935, .415)
static var sample_mesh: Mesh
var sample: MeshInstance3D
var box := Transform3D(Basis.IDENTITY, REST)
var action := ""
var phase := 0.
var weight := 0.
var crouch := 0.
var _height := .76
var _width := .38
var _low := 0.
var _reach := 0.
var _clock := 0.

func clear() -> void:
	action = ""
	weight = 0.
	_low = 0.
	_reach = 0.
	crouch = 0.
	if sample: sample.hide()

## Farm work follows task time, including after a save, pause or time change.
func worker(p: Dictionary, times: Dictionary, dt: float) -> void:
	var task: String = "" if p.moving else p.state
	var left := float(p.task.get("left", 0.))
	var next := "carry" if not p.carrying.is_empty() else ""
	var fraction := 0.
	match task:
		"harvesting":
			next = "pick"
			fraction = 1. - left / times.harvest
		"lifting", "loading":
			next = task
			fraction = 1. - left / times.lift
		"stowing":
			next = "stowing"
			fraction = 1. - left / times.drop
		"researching":
			next = "research"
		"planting", "driving", "hauling":
			clear()
			return
	prepare(next, fraction, dt)

## Both the dockhand and regular workers use the same arm span, shelf and
## squat model. A grip stays low on lift until ownership changes to hands.
func prepare(next: String, fraction: float, dt: float, clerk := false) -> void:
	if sample and next != "research": sample.hide()
	phase = clampf(fraction, 0., 1.)
	_width = .294 if clerk else .38
	var low := 0.
	var push := 0.
	var grip := 1.
	if not next in ["carry", "release", ""]: _height = .76
	if next == "research":
		if action != next: _clock = 0.
		_clock += dt
	elif next == "pick":
		# The cut bunch passes chest height before the elbows settle around the load.
		grip = smoothstep(.67, .98, phase)
		low = .33 * sin(PI * grip)
	elif next == "lifting" or next == "loading":
		_height = .04 if next == "lifting" else .76
		low = smoothstep(.05, .8, phase)
		push = low
	elif next == "stowing":
		low = smoothstep(.08, .86, phase)
		push = smoothstep(.26, .97, phase)
	elif next == "collect":
		_height = 0.
		low = smoothstep(.03, .39, phase) * (1. - smoothstep(.49, .96, phase))
		grip = smoothstep(.02, .37, phase)
		push = low
	elif next == "deliver":
		low = smoothstep(.02, .6, phase)
		push = smoothstep(.18, .65, phase)
		grip = 1. - smoothstep(.68, 1., phase)
	elif next == "carry":
		# A saved game or a direct harvest can start mid-carry.
		if action.is_empty(): weight = 1.
		# Let a low pickup rise through the first step, rather than snapping up.
		low = move_toward(_low, 0., dt*2.6)
		push = move_toward(_reach, 0., dt*3.)
	elif next.is_empty():
		weight = move_toward(weight, 0., dt * 4.)
		if weight <= 0. or action in ["pick", "research"]:
			clear()
			return
		next = "release"
		low = move_toward(_low, 0., dt*4.)
		push = move_toward(_reach, 0., dt*4.)
		grip = weight
	action = next
	weight = move_toward(weight, grip, dt * 6.)
	_low = low
	_reach = push
	crouch = low * (.98 if _height < .2 else .23)

func _arm(rig, j: int, wrist: Vector3, fingers: Vector3, curl: float) -> void:
	var side := j*2. - 1.
	var idx := 6 + j*7
	var start: Transform3D = rig.pose[idx+2]
	var k := smoothstep(0., 1., weight)
	var palm: Basis = rig.hand_basis(side, Vector3(-side,.15,0), fingers)
	var end := start.basis.orthonormalized().slerp(palm, k)
	var to := start.origin.lerp(wrist, k)
	to.x += side * .075 * sin(PI*k)
	rig._solve(idx, to, Vector3(side*.62,-.78,-.35), end)
	rig.fingers_pose(j, end, lerpf(.28, curl, k), 0.)

func _lean(rig, tilt: float, nod: float, yaw := 0.) -> void:
	rig.pose[1].basis = Basis.from_euler(Vector3(tilt, yaw*.4, 0.) * weight) * rig.pose[1].basis
	rig.pose[2].origin = rig._joint(2)
	rig.pose[2].basis = Basis.from_euler(Vector3(nod, yaw, 0.) * weight) * rig.pose[2].basis
	rig.pose[17].origin = rig._joint(17)

func apply(rig, _dt: float) -> void:
	if action.is_empty(): return
	if action == "research":
		_study(rig)
		return
	if rig.gesture == "pick" and rig.acting.tool:
		var bunch: Node3D = rig.acting.tool
		bunch.position.y -= .40 * weight
		bunch.visible = bunch.visible and action == "pick" and phase < .96
	var squat := smoothstep(.28, .93, crouch)
	_lean(rig, -.065 + .26*_reach + .23*squat, .12 + .24*_low)
	var hip: Vector3 = rig.pose[0].origin
	var scale: float = rig.sk.scale.y
	var carried := REST + Vector3(hip.x*.62, (hip.y-.94)*.48*(1.-_low), 0.)
	# Shelf and loose crates use world metres even on shorter residents.
	var contact := Vector3(0., _height, .56-.10*squat) / scale
	var at := carried.lerp(contact, _low)
	at.z += (.048 if _height > .2 else -.045) * sin(PI*_reach)
	var roll: float = (.045*rig.pose[1].basis.z.x - hip.x*.47) * (1.-_low)
	box = Transform3D(Basis.from_euler(Vector3(-.035*(1.-_low), 0., roll)), at * scale)
	if weight <= 0.: return
	for j in 2:
		var side := j*2. - 1.
		var wrist := (box * Vector3(_width*side, .16+.14*_low, -.075-.08*_low)) / scale
		_arm(rig, j, wrist, Vector3(0.,.08,1.), .51)

## Swirl a specimen, check it against the light and make a reading. The
## single shared mesh follows the solved palm even when the reach is limited.
func _study(rig) -> void:
	if not sample:
		if not sample_mesh:
			var holder := Node3D.new()
			Art._tube(holder, .047, .047, .105, "23b097", Vector3.ZERO)
			Art._tube(holder, .047, .025, .037, "b6f4de", Vector3.UP*.071)
			Art._tube(holder, .025, .025, .045, "ccf6e3", Vector3.UP*.108)
			Art._tube(holder, .026, .029, .025, "c77a35", Vector3.UP*.137)
			Art._tube(holder, .048, .048, .037, "fff2c0", Vector3.UP*.018)
			sample_mesh = Bake.bake(holder.get_children())
			holder.free()
		sample = MeshInstance3D.new()
		sample.mesh = sample_mesh
		sample.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sample.visibility_range_end = 22.
		rig.sk.add_child(sample)
	var u := fmod(_clock, 4.6)
	var inspect := smoothstep(.84, 1.98, u) * (1.-smoothstep(2.98, 4.2, u))
	var swirl := sin(_clock*6.2)
	var lean := 1. - inspect
	_lean(rig, .18*lean, .48*lean + .05, -.18+.08*swirl)
	var base: float = 1.04 / rig.sk.scale.y
	var hand := Vector3(-.18 + .095*inspect, lerpf(base,1.52,inspect), .46-.11*inspect)
	hand.x += .032*swirl
	hand.z += .025*cos(_clock*6.2)
	_arm(rig, 0, hand, Vector3(.25,.08,1.), .88)
	_arm(rig, 1, Vector3(.17-.055*inspect,base+.115*inspect,.46-.095*inspect), Vector3(0.,-.44,1.), .28)
	sample.visible = weight > .65
	sample.position = rig.pose[8].origin + Vector3(.064,.02,.083)
	sample.rotation = Vector3(.12*swirl,0.,.19*cos(_clock*6.2))
