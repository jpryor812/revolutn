extends RefCounted
## Knock-out: nobody dies, they see stars. Owned by frontier_rig.gd, which gameplay calls:
##
##   rig.knock_out(push, speed, floor_normal, on_dirt, side)
##       push          world direction the blow travels (they topple that way)
##       speed         their velocity when hit, optional
##       floor_normal  ground slope under them, optional
##       on_dirt       true puffs dust on landing
##       side          -1 or 1, which shoulder turns
##   rig.get_up()      wakes them: sits or pushes up, crouches, stands. About 2.3 s.
##   rig.is_down()     true until they are standing again; rig.recovered fires at that moment.
##
## Keep calling rig.update(state, delta) as usual the whole time; it plays this instead of
## walking and blends back into whatever state you pass. The body stays at its gameplay
## origin. The held gun drops beside them and returns to the hand on the way up. To have it
## stay dropped, call rig.set_gun("") before get_up().
const Fall := preload("res://scripts/anim/frontier_fall.gd")
const RISE_TIME := 2.3
enum {FALLING, LYING, RISING}
## Four ways to go: over backward with the heels kicking up, a full turn on the spot and then down,
## a hard sit followed by a slow flop, and flat on the face when the blow comes from behind.
## Anyone in a skirt sinks to her knees and sways there instead.
enum {HEELS, SPIN, SIT, FACE, KNEEL}
const LENGTH := [.94, 1.12, 1.45, .94, 1.25]
static var _last := 0

var phase := FALLING
var t := 0.
var fall: RefCounted
var rig: Node3D
var lying := {}
var axis := Vector3.FORWARD
var on_back := true
var gun_rest := Transform3D.IDENTITY
var stars: Node3D
var _wake := false
var droop := 0.                       # how far the moustache has wilted, radians
var _flap := 0.
var style := HEELS
var length := .94
var start := {}
var end := {}
var _hat_from := Transform3D.IDENTITY
var _hat_to := Transform3D.IDENTITY
var _hat := false                     # he has a hat and it is off
var _spun := 0.

## The officer's parrot leaves when he goes over and comes back when he is up. 0 sitting, 1 hovering.
func parrot(dt: float) -> float:
	_flap = move_toward(_flap, 0. if phase == RISING and t > RISE_TIME*.6 else 1., dt*2.6)
	return smoothstep(0., 1., _flap)

func _init(owner: Node3D, push: Vector3, speed: Vector3, normal: Vector3, dirt: bool, side: float) -> void:
	rig = owner
	fall = Fall.new(rig, push, speed, normal, dirt, side)
	fall.dressed = true
	axis = fall.downrange
	# Pick the fall from where the blow came, and not the same one twice running.
	_last += 1
	if axis.z > .55: style = FACE if _last%2 else SPIN
	elif absf(axis.x) > .75: style = SPIN if _last%3 else SIT
	else: style = [HEELS, SIT, SPIN][_last%3]
	if rig.sk.has_meta("skirt"): style = KNEEL
	length = LENGTH[style]
	_spun = -1. if side < 0. else 1.
	start = _read(rig.pose)
	if style == SIT:
		fall.silent = true
		fall.sample(1., rig)
		end = _read(rig.pose)
		_write(start)
	var who := String(rig.sk.get_meta("name", ""))
	if rig._extra.has("Hat") and not who in ["villager_d", "elder"]:
		_hat = true
		_hat_from = rig.pose[rig._extra["Hat"]]
		# It comes down where he can reach it when he sits up.
		_hat_to = Transform3D(Basis.from_euler(Vector3(.10, 1.9*_spun, -.06)), Vector3(.46, .045, .30)+axis*Vector3(.35, 0, .35))

func wake() -> void:
	_wake = true

## Returns true while the figure is fully under our control, false once it is standing.
func advance(dt: float) -> bool:
	t += dt
	match phase:
		FALLING:
			var u := minf(t/length, 1.)
			match style:
				SIT: _write(_drop(u))
				KNEEL: _write(_sink(u))
				_: fall.sample(u, rig)
			if style == KNEEL and rig.gun: rig.gun.transform = fall.gun_at(u)
			if style == SPIN:
				# Round once on one heel, arms out, before the knees go.
				var turn := Transform3D(Basis(Vector3.UP, _spun*TAU*smoothstep(0., .62, u)), Vector3.ZERO)
				for i in 32: rig.pose[i] = turn*rig.pose[i]
				if rig.gun: rig.gun.transform = turn*rig.gun.transform
			if style == HEELS: _kick_up(sin(PI*smoothstep(.50, 1., u)))
			_fling_hat(t)
			_daze(smoothstep(.5, 1., u))
			droop = -.35*sin(PI*smoothstep(0., .5, u))+.95*smoothstep(.55, 1., u)
			rig._dress(dt)
			rig.apply_pose()
			if u >= 1.:
				phase = LYING; t = 0.
				lying = _read(rig.pose)
				on_back = rig.pose[1].basis.z.y > -.2
				if rig.gun: gun_rest = rig.gun.transform
				_star_ring()
		LYING:
			_write(_dizzy(t))
			_fling_hat(9.)
			droop = .95
			_daze(1.)
			rig._dress(dt)
			rig.apply_pose()
			_spin_stars()
			if _wake and t > .25:
				phase = RISING; t = 0.
				lying = _read(rig.pose)
				if is_instance_valid(stars): stars.queue_free()
		RISING:
			return t < RISE_TIME
	return true

## Called by the rig after it has posed the state it would be in if it were standing.
func blend(dt: float) -> void:
	var u := clampf(t/RISE_TIME, 0., 1.)
	var stand := _read(rig.pose)
	var grip: Transform3D = rig.pose[8].affine_inverse()*rig.gun.transform if rig.gun else Transform3D.IDENTITY
	_find = smoothstep(.34, .52, u)
	# The moustache hangs, then boings back.
	droop = .95*(1.-smoothstep(.30, .40, u))+(.55*exp(-(u-.35)*9.)*sin((u-.35)*46.) if u > .35 else 0.)
	var keys := [lying, _kneel(u*9., true) if style == KNEEL else _sit(stand) if on_back else _all_fours(stand), _squat(stand), stand]
	var times := [0., .36, .68, 1.]
	var i := 0 if u < times[1] else (1 if u < times[2] else 2)
	var f := smoothstep(times[i], times[i+1], u)
	_write(_mix(keys[i], keys[i+1], f))
	_reach_hat(u)
	_wear_hat(u)
	if rig.gun:
		# The right hand scoops it up on the way to the crouch and keeps it from there.
		var pick := smoothstep(.40, .62, u)
		var held: Transform3D = rig.pose[8]*grip
		rig.gun.transform = Transform3D(gun_rest.basis.orthonormalized().slerp(held.basis.orthonormalized(), pick).scaled(grip.basis.get_scale()), gun_rest.origin.lerp(held.origin, pick))
	_daze(1.-smoothstep(.25, .75, u))
	# A shake of the head to clear it.
	var shake := sin(u*34.)*.34*smoothstep(.30, .42, u)*(1.-smoothstep(.52, .72, u))
	rig.pose[2].basis = rig.pose[2].basis*Basis(Vector3.UP, shake)
	rig._dress(dt)

# ---------------------------------------------------------------- the falls

## Sits down hard, sways with his legs stuck out, then goes over.
func _drop(u: float) -> Dictionary:
	var hip: Vector3 = start.hip.origin
	var sat := _mix(start, start, 0.)
	var sway := sin(u*15.)*.10*(1.-u)
	sat.hip = Transform3D(Basis(Vector3.RIGHT, -.16), Vector3(hip.x+axis.x*.10, .165, hip.z-.10))
	sat.chest = Basis.from_euler(Vector3(.16, 0., sway)); sat.head = Basis.from_euler(Vector3(.10, .3*sin(u*11.), sway*1.8)); sat.cape = sat.chest
	for j in 2:
		var side := float(j*2-1)
		sat.foot[j] = [Vector3(hip.x+side*.24, .115, hip.z+.66), Basis.from_euler(Vector3(-.55, side*.45, 0.)), Vector3(side*.3, .9, .5)]
		sat.hand[j] = [Vector3(hip.x+side*.36, .115, hip.z+.02), Basis(Vector3.RIGHT, .3), Vector3(side*.8, .2, -.5)]
		sat.hem[j] = Basis(Vector3.RIGHT, 1.45)
	var k := _mix(start, sat, _thud(u/.34)) if u < .60 else _mix(sat, end, smoothstep(.60, .97, u))
	if u < .34:   # feet leave the ground on the way
		for j in 2: k.foot[j][0].y += .22*sin(PI*u/.34)
	if rig.gun:
		var rest: Transform3D = fall.gun_at(1.)
		rig.gun.transform = fall.carried.interpolate_with(rest, smoothstep(.1, .42, u))
		rig.gun.transform.origin.y += .25*sin(PI*smoothstep(.1, .42, u))
	return k

## Dropped to the knees, sitting on the heels, skirt spread round her, head going in circles.
func _kneel(s: float, sore: bool) -> Dictionary:
	var k := _mix(start, start, 0.)
	var at := Vector3(start.hip.origin.x+axis.x*.12, 0., start.hip.origin.z+axis.z*.10)
	var sway := Vector2(sin(s*2.1), cos(s*2.1))
	k.hip = Transform3D(Basis.from_euler(Vector3(.04, 0., .05*sway.x)), at+Vector3(.02*sway.x, .335, -.10))
	k.chest = Basis.from_euler(Vector3(.13+.06*sway.y, 0., .13*sway.x))
	k.head = Basis.from_euler(Vector3(.12+.14*sway.y, .12*sway.x, .26*sway.x))
	k.cape = k.chest
	for j in 2:
		var side := float(j*2-1)
		k.foot[j] = [at+Vector3(side*.10, .105, -.28), Basis(Vector3.RIGHT, 1.35), Vector3(side*.12, -.35, 1.)]
		k.hand[j] = [at+Vector3(side*.235, .42, .13), hand_down(side), Vector3(side*.9, -.2, -.4)]
		k.hem[j] = Basis(Vector3.RIGHT, .35)
	if sore: k.hand[0] = [k.hip.origin+k.chest*Vector3(-.21, .66, .10), Basis(Vector3.RIGHT, -2.7)*Basis(Vector3.BACK, -.3), Vector3(-.8, -.4, .3)]
	return k

func hand_down(side: float) -> Basis: return rig.hand_basis(side, Vector3(0., -1., .1), Vector3(-side*.15, 0., 1.))

func _sink(u: float) -> Dictionary:
	var down := _kneel(0., false)
	var k := _mix(start, down, _thud(u/.55))
	# Hands fly out on the way, and the knees bounce once.
	for j in 2: k.hand[j][0] += Vector3((j*2-1)*.22, .30, .05)*sin(PI*smoothstep(0., .75, u))
	k.hip.origin.y += .045*sin(PI*smoothstep(.55, .85, u))
	return k

static func _thud(u: float) -> float:
	u = clampf(u, 0., 1.)
	return u*u*(2.2-1.2*u)

## Flat on his back, the heels carry on over.
func _kick_up(amount: float) -> void:
	if amount < .01: return
	for j in 2:
		var i := 3+7*j
		var side := float(j*2-1)
		var foot: Transform3D = rig.pose[i+2]
		var up: Vector3 = rig.pose[0].origin-axis*(.22+.10*j)+Vector3(side*.16, .74-.16*j, 0.)
		rig._solve(i, foot.origin.lerp(up, amount*.92), Vector3(side*.3, .6, 0.)+axis*.8, foot.basis*Basis(Vector3.RIGHT, -.5*amount))
		rig.pose[i+6].origin = rig._joint(i+6)

# ---------------------------------------------------------------- the hat

func _fling_hat(at: float) -> void:
	if not _hat: return
	var f := clampf((at-.07)/.98, 0., 1.)
	if f <= 0.: _hat_from = rig.pose[2]*Transform3D(Basis.IDENTITY, rig.bind[rig._extra["Hat"]]-rig.bind[2])
	var hop := clampf((f-.80)/.20, 0., 1.)
	var go := minf(f/.80, 1.)
	var p := _hat_from.origin.lerp(_hat_to.origin, go*.92+.08*hop)+Vector3.UP*(1.25*4.*go*(1.-go)*.62+.11*sin(PI*hop))
	var spin := Basis(Vector3.UP, TAU*1.5*(1.-f))*Basis(Vector3(.8, 0, .6).normalized(), TAU*(1.-go))
	rig.hat_at = Transform3D(spin.orthonormalized()*_hat_from.basis.orthonormalized().slerp(_hat_to.basis, go), p)

var _find := 0.

## The free hand pats about for the hat, brings it up, knocks the dust off and puts it on.
func _reach_hat(u: float) -> void:
	if not _hat: return
	var brim := _hat_path(u)
	var lift := smoothstep(.54, .80, u)
	var b: Basis = rig.hand_basis(1., brim.basis*Vector3(-.80, -.45*lift+.2, -.40), brim.basis*Vector3(-.50, .30-.7*(1.-lift), .78))
	var wrist: Vector3 = brim*Vector3(.168, .020, .050)-b*Vector3(-.030*rig.fist, -.105, .018)
	var w := _find*(1.-smoothstep(.95, 1., u))
	var was: Transform3D = rig.pose[15]
	var pole: Vector3 = rig.pose[14].origin-rig.pose[13].origin
	rig._solve(13, was.origin.lerp(wrist, w), pole.lerp(Vector3(.8, -.4, .1), w), _turn(was.basis, b, w))
	rig.fingers_pose(1, rig.pose[15].basis, .5, 0.)

func _hat_path(u: float) -> Transform3D:
	var head := Transform3D(rig.pose[2].basis, rig.pose[2]*(rig.bind[rig._extra["Hat"]]-rig.bind[2]))
	var lap := Transform3D(Basis.from_euler(Vector3(.9, 0., .3+.22*sin(u*70.))), rig.pose[1]*Vector3(.17, .08, .40))
	var a := _hat_to.interpolate_with(lap, smoothstep(.54, .70, u))
	return a.interpolate_with(head, smoothstep(.80, .95, u))

func _wear_hat(u: float) -> void:
	if not _hat: return
	rig.hat_at = _hat_path(u) if u < .985 else null

func _daze(amount: float) -> void:
	rig.fabric.set_instance_shader_parameter("dizzy", amount)
	rig._blink = .26*amount

# ---------------------------------------------------------------- poses as hand, foot and spine targets

func _read(p: Array[Transform3D]) -> Dictionary:
	var k := {"hip": p[0], "chest": p[1].basis, "head": p[2].basis, "cape": p[17].basis, "foot": [], "hand": [], "hem": []}
	for j in 2:
		var i := 3+7*j
		k.foot.append([p[i+2].origin, p[i+2].basis, (p[i+1].origin-p[i].origin).normalized()])
		k.hand.append([p[i+5].origin, p[i+5].basis, (p[i+4].origin-p[i+3].origin).normalized()])
		k.hem.append(p[i+6].basis)
	return k

func _mix(a: Dictionary, b: Dictionary, f: float) -> Dictionary:
	var k := {"hip": Transform3D(_turn(a.hip.basis, b.hip.basis, f), a.hip.origin.lerp(b.hip.origin, f)), "foot": [], "hand": [], "hem": []}
	for n in ["chest", "head", "cape"]: k[n] = _turn(a[n], b[n], f)
	for j in 2:
		for n in ["foot", "hand"]:
			k[n].append([a[n][j][0].lerp(b[n][j][0], f), _turn(a[n][j][1], b[n][j][1], f), a[n][j][2].lerp(b[n][j][2], f)])
		k.hem.append(_turn(a.hem[j], b.hem[j], f))
	return k

func _turn(a: Basis, b: Basis, f: float) -> Basis:
	return a.orthonormalized().slerp(b.orthonormalized(), f)

func _write(k: Dictionary) -> void:
	var p: Array[Transform3D] = rig.pose
	p[0] = k.hip
	p[1] = Transform3D(k.chest, rig._joint(1))
	p[2] = Transform3D(k.head, rig._joint(2))
	p[17] = Transform3D(k.cape, rig._joint(17))
	for j in 2:
		var i := 3+7*j
		rig._solve(i, k.foot[j][0], k.foot[j][2], k.foot[j][1])
		p[i+6] = Transform3D(k.hem[j], rig._joint(i+6))
		rig._solve(i+3, k.hand[j][0], k.hand[j][2], k.hand[j][1])
		rig.fingers_pose(j, p[i+5].basis, .42, 0.)

## Flat out: breathing, head lolling, one hand and one foot wandering about.
func _dizzy(s: float) -> Dictionary:
	if style == KNEEL: return _mix(lying, _kneel(s, false), smoothstep(0., .4, s))
	var k := _mix(lying, lying, 0.)
	var ease := smoothstep(0., .6, s)
	k.head = Basis(axis, ease*.34*sin(s*1.9))*k.head
	k.chest = Basis(axis, ease*.05*sin(s*1.9-.5))*k.chest
	k.hip.origin.y += ease*.006*sin(s*2.6)
	k.hand[0][0] += Vector3(.05*sin(s*2.3), .05+.05*sin(s*3.1), .04*cos(s*2.3))*ease
	k.foot[1][0] += Vector3(0., .03+.03*sin(s*2.1), 0.)*ease
	k.foot[0][1] = Basis(Vector3.UP, ease*.16*sin(s*4.2))*k.foot[0][1]
	return k

func _sit(stand: Dictionary) -> Dictionary:
	var k := _mix(lying, stand, 0.)
	var hip: Vector3 = lying.hip.origin
	k.hip = Transform3D(Basis(Vector3.RIGHT, -.22), Vector3(hip.x, .165, hip.z))
	k.chest = Basis(Vector3.RIGHT, .30)
	k.head = Basis(Vector3.RIGHT, .38)*Basis(Vector3.UP, -.2)
	k.cape = k.chest
	for j in 2:
		var side := float(j*2-1)
		k.foot[j] = [Vector3(hip.x+side*.17, .105, hip.z+(.50 if j == 0 else .62)), Basis(Vector3.UP, side*.25), Vector3(side*.35, .75, .7)]
		k.hem[j] = Basis(Vector3.RIGHT, 1.45)
	# One hand props him up, the other goes to the sore head.
	k.hand[1] = [Vector3(hip.x+.30, .11, hip.z-.26), Basis(Vector3.RIGHT, .5), Vector3(.6, .1, -.8)]
	k.hand[0] = [Vector3(hip.x-.20, .80, hip.z+.20), Basis(Vector3.RIGHT, -2.7)*Basis(Vector3.BACK, -.3), Vector3(-.8, -.4, .3)]
	return k

func _all_fours(stand: Dictionary) -> Dictionary:
	var k := _mix(lying, stand, 0.)
	var hip: Vector3 = lying.hip.origin
	k.hip = Transform3D(Basis(Vector3.RIGHT, 1.05), Vector3(hip.x, .43, hip.z-.10))
	k.chest = Basis(Vector3.RIGHT, 1.20)
	k.head = Basis(Vector3.RIGHT, .95)
	k.cape = k.chest
	for j in 2:
		var side := float(j*2-1)
		k.foot[j] = [Vector3(hip.x+side*.14, .12, hip.z-.52), Basis(Vector3.RIGHT, 1.25), Vector3(side*.1, -1., .35)]
		k.hand[j] = [Vector3(hip.x+side*.21, .115, hip.z+.36), Basis(Vector3.RIGHT, -.2), Vector3(side*.7, 0., -.6)]
		k.hem[j] = Basis(Vector3.RIGHT, 1.2)
	return k

func _squat(stand: Dictionary) -> Dictionary:
	var k := _mix(lying, stand, 1.)
	var from: Vector3 = lying.hip.origin
	var at := Vector3(from.x, 0., from.z)*.42
	k.hip = Transform3D(Basis(Vector3.RIGHT, .25), at+Vector3(0., .47, -.12))
	k.chest = Basis(Vector3.RIGHT, .80)
	k.head = Basis(Vector3.RIGHT, .45)
	k.cape = k.chest
	for j in 2:
		var side := float(j*2-1)
		k.foot[j] = [at+Vector3(side*.16, .10, .10*side), Basis(Vector3.UP, side*.16), Vector3(side*.35, .05, 1.)]
		k.hand[j] = [at+Vector3(side*.23, .50, .30), Basis(Vector3.RIGHT, -.7), Vector3(side*.8, -.3, -.5)]
		k.hem[j] = Basis(Vector3.RIGHT, .9)
	return k

# ---------------------------------------------------------------- stars

static var _star_mesh: ArrayMesh
static func _star() -> ArrayMesh:
	if _star_mesh: return _star_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in [1., -1.]:
		for i in 10:
			var r0 := .034 if i%2 == 0 else .015
			var r1 := .015 if i%2 == 0 else .034
			var a := TAU*i/10.+PI*.5; var b := TAU*(i+1)/10.+PI*.5
			var pts := [Vector3(0, 0, .011*face), Vector3(cos(a)*r0, sin(a)*r0, 0), Vector3(cos(b)*r1, sin(b)*r1, 0)]
			if face > 0.: pts.reverse()
			for q in pts: st.add_vertex(q)
	st.generate_normals()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("ffd23c"); m.emission_enabled = true; m.emission = Color("ffae1a"); m.emission_energy_multiplier = .8
	m.metallic = .3; m.roughness = .35
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED; m.billboard_keep_scale = true   # always face on, even looking down at them
	st.set_material(m)
	_star_mesh = st.commit()
	return _star_mesh

func _star_ring() -> void:
	stars = Node3D.new()
	rig.sk.add_child(stars)
	for i in 5:
		var s := MeshInstance3D.new()
		s.mesh = _star(); s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.visibility_range_end = 45.
		stars.add_child(s)
	_spin_stars()

func _spin_stars() -> void:
	if not is_instance_valid(stars): return
	var head: Transform3D = rig.pose[2]
	stars.position = head*Vector3(0., .20, .02)+Vector3.UP*.26
	for i in stars.get_child_count():
		var a := TAU*i/5.+t*3.2
		var s: Node3D = stars.get_child(i)
		s.position = Vector3(cos(a)*.21, .025*sin(a*2.+t), sin(a)*.21)
		s.scale = Vector3.ONE*minf(1., t*3.)*(1.15+.3*sin(t*4.+i*1.7))
