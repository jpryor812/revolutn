extends Node
## Light rig for assets/models/props/horse.glb: no skeleton, just a few turning parts.
##
##   var rig := preload("res://scripts/anim/horse_rig.gd").new()
##   horse.add_child(rig); rig.setup(horse)          # horse = the instantiated glb
##   rig.wheels = [cart.find_child("wheel_l"), cart.find_child("wheel_r")]   # optional
##   rig.update(speed_in_metres_per_second, delta)   # every frame; 0 = standing
##
## Blinks, flicks an ear, and the mane bounces behind every nod.
## Walks below about 1.8 m/s, trots above it, idles (breath, ear-height nod, tail) at rest.
const WHEEL_RADIUS := .60
const LEGS := {"fl": 0., "br": .5, "fr": .5, "bl": 0.}
const TROT := {"fl": 0., "br": 0., "fr": .5, "bl": .5}
const WALK := {"fl": 0., "br": .25, "fr": .5, "bl": .75}

var wheels: Array = []
var cycle := 0.
var clock := 0.
var pace := 0.
var _n := {}
var _rest := {}
var _blink := 2.
var _flick := 1.5
var _swing := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]      # mane locks: sideways and lengthwise swing
var _speed := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _last := Vector2.ZERO

func setup(horse: Node3D) -> void:
	for key in ["body", "neck", "tail", "ear_l", "ear_r", "lid_l", "lid_r", "mane_0", "mane_1", "mane_2"]+LEGS.keys().map(func(k): return "leg_"+k)+LEGS.keys().map(func(k): return "leg_"+k+"_shin"):
		var n := horse.find_child(key, true, false) as Node3D
		if n:
			_n[key] = n
			_rest[key] = n.transform

func _turn(key: String, euler: Vector3, shift := Vector3.ZERO) -> void:
	if _n.has(key):
		var r: Transform3D = _rest[key]
		_n[key].transform = Transform3D(r.basis*Basis.from_euler(euler), r.origin+shift)

func update(speed: float, delta: float) -> void:
	clock += delta
	pace = lerpf(pace, speed, 1.-exp(-6.*delta))
	var go := smoothstep(.05, .7, absf(pace))
	var trot := smoothstep(1.5, 2.2, absf(pace))
	var stride := lerpf(1.35, 2.5, trot)
	cycle = fposmod(cycle+pace*delta/stride, 1.)
	var bounce := absf(sin(cycle*TAU))*.055*trot*go+sin(cycle*TAU*2.)*.012*(1.-trot)*go
	_turn("body", Vector3(.012*sin(cycle*TAU*2.)*go, 0., .018*sin(cycle*TAU)*go*(1.-trot)), Vector3(0., bounce-.012*trot+.004*sin(clock*1.7)*(1.-go), 0.))
	_turn("neck", Vector3(.05*sin(cycle*TAU*2.+.6)*go+.035*sin(clock*.8)*(1.-go)-.04*trot, .05*sin(clock*.37)*(1.-go), 0.))
	_turn("tail", Vector3(-.22*trot+.05*sin(clock*1.9), 0., .12*sin(clock*1.1)+.10*sin(cycle*TAU)*go))
	# The mane follows the neck late and overshoots.
	var nod := Vector2(_n.neck.rotation.x, bounce*6.) if _n.has("neck") else Vector2.ZERO
	var jerk := (nod-_last)/maxf(delta, .001) if delta > 0. else Vector2.ZERO
	_last = nod
	for i in 3:
		var h := minf(delta, .04)
		_speed[i] += (-_swing[i]*(150.-25.*i)-_speed[i]*(8.5-i)-Vector2(jerk.y, jerk.x)*(2.2+.8*i))*h
		_swing[i] = (_swing[i]+_speed[i]*h).limit_length(.22)
		_turn("mane_%d" % i, Vector3(_swing[i].y*.6, 0., _swing[i].x+.02*sin(clock*1.3+i)))
	_blink -= delta
	if _blink < -.16: _blink = randf_range(1.6, 5.)
	var shut := sin(PI*clampf(-_blink/.16, 0., 1.)) if _blink < 0. else 0.
	for k in ["lid_l", "lid_r"]:
		if _n.has(k): _n[k].transform = Transform3D(Basis(Vector3(.62, 0., -.80 if k == "lid_l" else .80).normalized(), shut*1.25)*_rest[k].basis, _rest[k].origin)
	_flick -= delta
	if _flick < -.5: _flick = randf_range(.8, 4.)
	var ear := sin(clampf(-_flick/.5, 0., 1.)*PI*3.)*.35 if _flick < 0. else 0.
	_turn("ear_l", Vector3(.06*sin(clock*.7)-.12*trot, 0., ear if fmod(clock, 2.) < 1. else 0.))
	_turn("ear_r", Vector3(.06*sin(clock*.9+1.)-.12*trot, 0., -ear if fmod(clock, 2.) >= 1. else 0.))
	for k: String in LEGS:
		var p := cycle+lerpf(WALK[k], TROT[k], roundf(trot))
		var a := p*TAU
		var hind := k.begins_with("b")
		var swing := sin(a)*lerpf(.30, .46, trot)*go
		# Folds while the leg travels forward, straight while it carries weight.
		var fold := pow(maxf(0., cos(a)), 1.4)*lerpf(.55, 1.15, trot)*go
		_turn("leg_"+k, Vector3(-swing-fold*(.18 if hind else .34), 0., 0.))
		_turn("leg_"+k+"_shin", Vector3(fold*(1.0 if not hind else .85), 0., 0.))
	for w in wheels:
		if is_instance_valid(w): w.rotation.x = fposmod(w.rotation.x+speed*delta/WHEEL_RADIUS, TAU)
