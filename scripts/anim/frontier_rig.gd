extends Node3D
## Poses the Frontier skeleton in model space (+Z forward). The hands and feet
## share an analytic two-link solve, so neither movement nor aim needs a clip clock.
##
## Every body in assets/models/characters/cast shares joints 0..31. Joints after that are
## optional dressing (Lids, Brow, RStache, LStache, Crest, Parrot) that hang off the head or chest; _dress()
## blinks them and lets them lag. Bodies without them still work.
##
## docs/CHARACTER_API.md lists every call gameplay may use. In short:
##   update(state, dt)            once a frame, always
##   play_gesture(name, hold)     act something out (gestures.gd); stop_gesture()
##   set_mood(name, seconds)      a feeling on the face (MOODS)
##   look_at_point(world, secs)   eyes first, then the head
##   knock_out(...) get_up() is_down() recovered     nobody dies, they see stars (knockout.gd)
signal recovered
signal gesture_done(which: String)
const Gestures := preload("res://scripts/anim/gestures.gd")
const Props := preload("res://scripts/combat/weapon_models.gd")
const Tails := preload("res://scripts/anim/coat_tails.gd")
## Each villager has a different native smile and ratio of lower lip to jaw.
const REST_JAW := {"villager_a":-.197,"villager_b":-.147,"villager_c":-.431,"villager_d":-.31}
## What each mood does to a face: lid (0 wide awake, 1 shut), brow (up, metres), tilt (inner ends up, radians),
## skew (one brow higher), jaw (open, radians), up / wide (mouth corners, metres), tongue (0 in, 1 lolling).
const MOODS := {
	"calm": {}, "pleased": {"brow": .002, "up": .003, "wide": .002, "jaw": .03},
	"laugh": {"lid": .22, "brow": .006, "tilt": .10, "jaw": .34, "up": .005, "wide": .004},
	"effort": {"lid": .34, "brow": -.011, "tilt": -.46, "jaw": .0, "up": -.016, "wide": .005},
	"alarm": {"lid": -.14, "brow": .018, "tilt": .20, "jaw": .30, "up": -.020, "wide": -.012},
	"hurt": {"lid": .80, "brow": -.002, "tilt": .34, "jaw": .05, "up": -.023, "wide": .004},
	"dizzy": {"lid": .30, "brow": .007, "tilt": .16, "skew": .006, "jaw": .26, "up": -.005, "tongue": 1.},
	"talking": {"brow": .004, "tilt": .06, "jaw": .10, "up": .001},
	"stern": {"lid": .20, "brow": -.003, "tilt": -.18, "up": -.011}}
var sk: Skeleton3D
var fabric: MeshInstance3D
var gun: Node3D
var muzzle: Node3D
var soldier := false
var _knock: RefCounted                # scripts/anim/knockout.gd while down
var _extra := {}
var _lag := Vector3.ZERO
var _lag_speed := Vector3.ZERO
var _head_at := Vector3.INF
var _head_speed := Vector3.ZERO
var _blink := 0.
var _mood := 0.
var _gaze_at := Vector2.ZERO
var _tails := .50
var girth := 0.                       # how far a stout body holds its arms out, metres
var cloth: RefCounted                 # coat_tails.gd, when the body has tail joints
var mood := ""                        # set_mood(); "" picks one from what the body is doing
var portrait_expression := {}         # close-up performance, empty on the estate
var _moods := MOODS
var rest_jaw := 0.
var rest_lid := .13
var _mood_left := 0.
var _flinch_now := 0.
var _land_now := 0.
var _notice := 0.                     # 1 while looking at somebody close by
var _face := {"lid": 0., "brow": 0., "tilt": 0., "skew": 0., "jaw": 0., "up": 0., "wide": 0., "tongue": 0.}
var bugle_at = null                   # the officer's bugle while it is off his hip
var fist := 1.                        # glove size, for closing hands on things
var pocket := .10                     # how far in front of the shoulder joint a rifle butt rests
var person := {}                      # gestures.gd PEOPLE: how this body stands and what it does when idle
var idles := true                     # false stops the little idle performances
var acting: RefCounted                # the running gesture
var gesture: String:
	get: return acting.name if acting else ""
var grin := ""                        # the running gesture's mood
var _idle_for := 0.
var _next_idle := 4.
var _ease := 0.                       # 1 standing about with nothing to do
var _wall := 0.                       # cover: 1 the wall is at his left, -1 at his right
var _ladder := {}                     # {feet, gap, first, step, count} in world metres while climbing
var _ledge := Vector3.INF             # world point his hands push down on while vaulting
var _size := 1.
var _look_for := 0.
var _look_point := Vector3.ZERO
var _turned := Vector2.ZERO
var _scan := 0.
var _tipped := -99.
var _banana: Node3D
var _cane: Node3D
var _drum: Node3D
var _drum_home := Transform3D.IDENTITY
var _curls := [[.3,.3,.3],[.3,.3,.3]]
var hat_at = null                     # Transform3D in model space while the hat is off his head
var rifle := false
var bind := PackedVector3Array()
var pose: Array[Transform3D] = []
var cycle := 0.0
var clock := 0.0
var drive := Vector3.ZERO
var stride := 0.0
var _jog := 0.0
var run := 0.0
var reach := 0.0
var slip := 0.0
var _tuck := 0.0
var lift := 0.0
var scramble := 0.0
var turn := 0.0
var trail := 0.0
var _trail_speed := 0.0
var _cloth_side := 0.0
var _side_speed := 0.0
var _breathing := 0.0
var _blink_left := 2.42
var _blink_count := 0
var _last_speed := 0.0
var _weight_shift := Vector3.ZERO
var footfall := false
var _lead := -1.0
var _flight := 0.0
var _draw := 0.
var _reload_phase := 0.
var _vault := 0.
var _ankle := [0.,0.]
var _slope := [Vector3.UP,Vector3.UP]
var _floor_ray := PhysicsRayQueryParameters3D.create(Vector3.ZERO,Vector3.DOWN,1)
var _aim_local := Vector3(0.,1.5,90.)
var _floor_check := false
var _hip_turn := 0.0
var _last_drive := Vector3.ZERO
var _reversal := 0.0
var contact_fraction := .49
var _plants := [Vector3.INF,Vector3.INF]
var _braced := 0.
var _gaze := 0.
var _reaction := 0.
var _guard := 0.

func setup(actor: Skeleton3D, scout := false) -> void:
	sk = actor
	fabric = actor.get_node("Tailored")
	for i in sk.get_bone_count():
		pose.append(sk.get_bone_global_rest(i))
		bind.append(pose[i].origin)
	for i in range(32,sk.get_bone_count()): _extra[sk.get_bone_name(i)] = i
	_tails = float(sk.get_meta("tails",.50))
	girth = float(sk.get_meta("girth",0.))
	fist = float(sk.get_meta("fist",1.))
	pocket = float(sk.get_meta("pocket",.10))
	var model := String(sk.get_meta("name",""))
	person = Gestures.PEOPLE.get(model,{})
	if model in REST_JAW:
		rest_jaw=REST_JAW[model]
		if model=="villager_c":rest_lid=.275
		_moods=MOODS.duplicate()
		_moods.calm={"lid":rest_lid,"jaw":rest_jaw,"wide":-.002,"up":-.004}
		_moods.pleased={"lid":rest_lid,"jaw":rest_jaw*.68,"brow":.002,"up":-.001}
		_moods.talking={"lid":rest_lid*.8,"jaw":rest_jaw*.45,"brow":.004,"tilt":.06}
		_face.jaw=rest_jaw
		_face.lid=rest_lid
		_blink_left=1.35+fmod(float(get_instance_id()%191)*.65,3.)
	_next_idle = 2.+fmod(float(get_instance_id()%997)*.37,float(person.get("often",6.)))
	_scan = fmod(float(get_instance_id()%97)*.013,.4)
	add_to_group("cast_rigs")
	if _extra.has("RTail") and _extra.has("LTail"): cloth = Tails.new(self,float(sk.get_meta("hem_y",.515)))
	if cloth and sk.has_meta("skirt"): cloth.stiff = 95.; cloth.room = .35      # a full skirt swings, it does not stream
	soldier = scout
	if scout:
		clock = float(sk.get_instance_id() % 379) * .021
		_blink_left = 1.+fmod(clock,3.)
		set_gun("hunting_rifle")
	update({}, .016)

func extinguish() -> void:
	fabric.set_instance_shader_parameter("hit", 0.)

func is_down() -> bool:
	return _knock != null

## Knocked silly: topple along push (world direction), then lie there with spinning eyes.
func knock_out(push: Vector3, speed := Vector3.ZERO, normal := Vector3.UP, dirt := false, side := 1.) -> void:
	_end_gesture()
	_stow()
	_knock = preload("res://scripts/anim/knockout.gd").new(self,push,speed,normal,dirt,side)

## Wake up, sit, shake it off and stand. Does nothing unless knocked out.
func get_up() -> void:
	if _knock: _knock.wake()

## Straight back onto the feet, no acting: for a respawn somewhere else.
func stand_up() -> void:
	if _knock and is_instance_valid(_knock.stars): _knock.stars.queue_free()
	_knock = null
	hat_at = null
	_plants = [Vector3.INF,Vector3.INF]
	fabric.set_instance_shader_parameter("dizzy",0.)

func set_gun(id: String) -> void:
	if gun:
		gun.hide()
		gun.queue_free()
		gun = null
		muzzle = null
	if id.is_empty():
		return
	rifle = Props.kind_of(id) == "rifle"
	gun = Props.make(id)
	sk.add_child(gun)
	_drum = gun.find_child("cylinder",true,false)
	if _drum: _drum_home = _drum.transform
	muzzle = gun.find_child("muzzle", true, false)
	update({}, 0.)

## Acts something out. Names and what they look like: docs/CHARACTER_API.md. `keep` repeats it until
## stop_gesture(). Returns false for an unknown name or while knocked out.
func play_gesture(which: String, keep := false) -> bool:
	if _knock or not Gestures.has(which): return false
	if acting:
		if acting.name == which and acting.hold == keep and not acting.leaving: return true
		_end_gesture()
	acting = Gestures.new(self,which,keep)
	grin = String(acting.g.get("mood",""))
	_idle_for = 0.
	return true

## Lets the current gesture finish by lowering the hands.
func stop_gesture() -> void:
	if acting: acting.stop()

func _end_gesture() -> void:
	if acting == null: return
	var which: String = acting.name
	acting.drop()
	acting = null
	grin = ""
	hat_at = null
	bugle_at = null
	if gun: gun.visible = true
	gesture_done.emit(which)

## Eyes first, then the head, for some seconds.
func look_at_point(world: Vector3, seconds := 2.) -> void:
	_look_point = world
	_look_for = seconds

func head_position() -> Vector3:
	return sk.to_global(pose[2]*Vector3(0.,.14,.05))

## Looks round for company a few times a second: people notice whoever is near, and the player tips his
## hat to Dona Remedios.
func _notice_others(dt: float, speed: float) -> void:
	_scan -= dt
	_look_for -= dt
	if _scan > 0.: return
	_scan = .35
	if _look_for > .0 or not is_inside_tree(): return
	var here := head_position()
	var best := 4.6
	for other in get_tree().get_nodes_in_group("cast_rigs"):
		if other == self or not other.is_visible_in_tree(): continue
		var there: Vector3 = other.head_position()
		var d := here.distance_to(there)
		if d > best: continue
		var to := (sk.global_basis.inverse()*(there-here)).normalized()
		if to.z < -.15: continue
		best = d
		_look_point = there
		_look_for = .5
		if d < 4. and to.z > .45 and String(other.sk.get_meta("name","")) == "elder" and String(sk.get_meta("name","")) == "player" and clock-_tipped > 45. and speed < 3.2 and acting == null:
			_tipped = clock
			play_gesture("hat_tip")
			if other.acting == null and not other.is_down(): other.set_mood("pleased",3.)

## Hip shots must launch from the presented pose even on the first frame.
func present(point: Vector3) -> void:
	reach = 1.
	_aim_local = sk.to_local(point)
	_arms((sk.to_local(point)-_joint(6)).normalized(),stride,cos(cycle*TAU),0.,0.,0.)

func muzzle_position() -> Vector3:
	return muzzle.global_position if muzzle else sk.to_global(pose[8].origin)

func _joint(i: int) -> Vector3:
	var p := sk.get_bone_parent(i)
	return pose[p] * (bind[i] - bind[p])

func _solve(i: int, target: Vector3, pole: Vector3, end: Basis) -> void:
	var origin := _joint(i)
	var upper := bind[i+1] - bind[i]
	var lower := bind[i+2] - bind[i+1]
	var axis := (target - origin).normalized()
	var d := clampf(origin.distance_to(target), absf(upper.length()-lower.length())+.001, upper.length()+lower.length()-.001)
	var along := (upper.length_squared() - lower.length_squared() + d*d) / (2.*d)
	var bend := pole.slide(axis).normalized() * sqrt(maxf(0., upper.length_squared() - along*along))
	var mid := origin + along*axis + bend
	var tip := origin + axis*d
	pose[i] = Transform3D(Basis(Quaternion(upper.normalized(), (mid-origin).normalized())), origin)
	pose[i+1] = Transform3D(Basis(Quaternion(lower.normalized(), (tip-mid).normalized())), mid)
	pose[i+2] = Transform3D(end, tip)

static var _sun: DirectionalLight3D
var _sun_check := 0.

## Tells the cloth how bright the day is, twice a second.
func _daylight(dt: float) -> void:
	if not portrait_expression.is_empty(): return
	_sun_check -= dt
	if _sun_check > 0. or not is_inside_tree(): return
	_sun_check = .5
	if not is_instance_valid(_sun) or not _sun.is_inside_tree():
		_sun = null
		for l in get_tree().root.find_children("*","DirectionalLight3D",true,false):
			if l.visible and l.get_world_3d() == get_world_3d(): _sun = l; break
		if not _sun: _sun_check = 3.; return
	fabric.set_instance_shader_parameter("day",clampf(_sun.light_energy,.12,1.1))

func update(st: Dictionary, dt: float) -> void:
	_daylight(dt)
	if _knock:
		if _knock.phase!=2:
			clock += dt
			_knock.advance(dt)
			return
	if _knock and not _knock.advance(dt):
		_knock = null
		hat_at = null
		_plants = [Vector3.INF,Vector3.INF]
		fabric.set_instance_shader_parameter("dizzy",0.)
		recovered.emit()
	var local_v: Vector3 = sk.global_basis.inverse() * st.get("velocity", Vector3.ZERO)
	var planar := Vector3(local_v.x,0,local_v.z)
	var speed := planar.length()
	var k := 1.-exp(-16.*dt)
	var climb: bool = st.get("climb",false)
	_tuck = st.get("cover",0.)
	var crouch: float = st.get("crouch",0.)
	var recoil: float = st.get("recoil",0.)
	var reload_t: float = st.get("reload",-1.)
	_reload_phase=clampf(reload_t,0.,1.)
	_draw=smoothstep(0.,1.,st.get("draw",0.))
	_vault=smoothstep(0.,.86,st.get("mantle_phase",0.)) if not climb else 0.
	var reload_weight := smoothstep(0.,.21,_reload_phase)*(1.-smoothstep(.69,1.,_reload_phase))
	var flinch: float = st.get("flinch",0.)
	_reaction = st.get("reaction",0.)
	_guard = lerpf(_guard,st.get("ready",0.),1.-exp(-9.*dt))
	var land: float = st.get("land",0.)
	_wall = lerpf(_wall,st.get("wall",0.)*_tuck,1.-exp(-12.*dt))
	_flinch_now = maxf(flinch,st.get("flash",0.)*.5)
	_land_now = land
	clock += dt
	run = lerpf(run,1. if st.get("sprint",false) else 0.,k)
	lift = lerpf(lift,st.get("air",0.) if not climb else 0.,k)
	slip = move_toward(slip, st.get("slide",0.), dt * 6.4)
	scramble = lerpf(scramble,1. if climb else st.get("mantle",0.),k)
	reach = lerpf(reach,st.get("aiming",0.),1.-exp(-23.*dt))
	turn = lerpf(turn,clampf(st.get("yaw_rate",0.)*.06,-.38,.38),k)
	stride = lerpf(stride,clampf(speed/2.,0.,1.),k)
	drive = drive.lerp(planar.normalized(),k)
	# Shift weight onto the outside foot and lead with a new step after a cut.
	if speed > 1.:
		if planar.normalized().dot(_last_drive)<-.55:
			_reversal = 1.
		_last_drive=planar.normalized()
	elif speed<.1:
		_last_drive=Vector3.ZERO
	_reversal = maxf(0.,_reversal-dt*6.)
	# The torso settles over the planted foot a beat after a change in direction.
	# Use the difference between intended and carried momentum, even on a stop.
	var momentum := planar.limit_length(7.) / 7.
	_weight_shift = _weight_shift.lerp(momentum,1.-exp(-7.5*dt))
	var load_shift := (momentum-_weight_shift).limit_length(.58)*(1.-slip)*(1.-lift)*(1.-scramble)*(1.-crouch)
	var pace := stride*(1.-slip)*(1.-lift)*(1.-scramble)
	# Speeds are in model space, so larger boots still cover the right distance.
	# One cycle contains two steps. Derive the reach from ground speed and the
	# time each foot bears weight, then let the heel recover during flight.
	_jog = lerpf(_jog, smoothstep(2.38, 4.3, speed) * (1. - crouch), k)
	var dash := run * _jog
	var cadence := lerpf(.72 + .31 * minf(speed, 2.6), 1.58 + .041 * speed, _jog) + .14 * dash
	# Shorter, quicker side steps clear the planted boot without crossing.
	var shuffle := absf(drive.x)*(1.-_jog)*smoothstep(.6,2.25,speed)
	cadence += .245*shuffle
	cadence *= minf(1., speed / .85)
	var contact := lerpf(.49, .305, _jog) - .068 * dash - .114*shuffle
	contact_fraction = contact
	var travel := minf(.405, speed * contact / maxf(.01, 2. * cadence))
	var old_cycle := cycle
	var rate := local_v.y/1.3 if climb else cadence * (1.-slip) * (1.-lift)
	cycle = fposmod(cycle + dt * rate, 1.)
	footfall = floor(old_cycle*2.)!=floor(cycle*2.) and pace>.34 and speed>.6 and not climb
	var beat := cos(TAU*cycle)
	if lift<.05:
		_lead = signf(beat) if absf(beat)>.1 else -1.
	_flight=lerpf(_flight,clampf(local_v.y/7.,-1.,1.),k)
	_breathing=lerpf(_breathing,run,1.-exp(-2.4*dt))
	_blink_left-=dt
	if _blink_left<0.:
		_blink_count+=1
		_blink_left=3.73+1.31*sin(_blink_count*2.39)
	_blink = smoothstep(0.,.079,_blink_left)*(1.-smoothstep(.105,.166,_blink_left))
	_mood = clampf(.35*run+.75*reach+.48*land+.61*recoil,0.,1.)
	var bounce := cos(TAU*2.*(cycle-contact*.5))
	var breath := sin(clock*2.43)+_breathing*.61*sin(clock*6.1)
	var point := sk.to_local(st.aim_point) if st.has("aim_point") else Vector3(0,1.5,80)
	_aim_local=point
	var aim := (point-Vector3(-.14,1.47-crouch*.544,0)).normalized()
	if absf(aim.y) > .998 or aim == Vector3.ZERO:
		aim = Vector3(0.,clampf(aim.y,-.98,.98),.16).normalized()
	var pitch := clampf(asin(aim.y),-1.12,.71)
	var yaw := clampf(atan2(aim.x,aim.z),-1.1,1.1)
	var low := crouch*(1.-slip)
	var cover_look := clampf(yaw,-.83,.83)*_tuck if not soldier else 0.
	_gaze = lerpf(_gaze,cover_look,1.-exp(-11.*dt))
	_braced = lerpf(_braced,reach*(1.-pace)*(1.-slip)*(1.-lift)*(1.-scramble)*(1.-low),1.-exp(-14.*dt))
	# Walk over a straight supporting leg. A running leg compresses on contact.
	var walk_drop := .035 - .026 * bounce
	var run_drop := .044 + .023 * bounce + .009 * dash
	var drop := lerpf(walk_drop, run_drop, _jog)
	var height := .955-.061*_braced-.045*shuffle-.062*absf(_reaction) - low*.501 - slip*.746 - land*.117 - pace*drop*(1.-low)
	height -= .033*_reversal + .134*_tuck + .049*load_shift.length()
	var sway := -.022*cos(TAU*(cycle-contact*.5))*pace*(1.-.52*_jog)+.004*breath+.028*drive.x*_reversal
	var twist := pace*.088*beat*drive.z+.09*_reaction
	_hip_turn=lerp_angle(_hip_turn,drive.x*.4*pace,k)
	var bank := smoothstep(0.,1.,slip)
	var pelvis := Basis.from_euler(Vector3(0,twist-.11*reach-.13*_braced+bank*.47+_hip_turn,-sway-.16*bank))
	# Standing about: weight on one hip, the other knee loose, chest lifted.
	_ease = lerpf(_ease,(1. if stride<.12 else 0.)*(1.-reach)*(1.-lift)*(1.-slip)*(1.-scramble)*(1.-low)*(1.-_tuck),1.-exp(-6.*dt))
	var lazy: float = _ease*float(person.get("weight",0.))
	pelvis = Basis.from_euler(Vector3(0.,.10*lazy-1.02*_wall,.075*lazy))*pelvis
	height -= .012*absf(lazy)
	sway += .038*lazy
	pose[0] = Transform3D(pelvis,Vector3(sway+.10*_wall+.052*bank-.044*_reaction,height,-low*.215-.027*pace*drive.z))
	var lean := .034+.077*_braced+(.023+.033*_jog+.049*dash)*pace*drive.z+.57*low+.145*_tuck-.42*bank+.27*land+.18*scramble-.58*pitch*reach-flinch-.064*recoil+.065*_reversal+.126*load_shift.z
	var idle := (1.-stride)*(1.-reach)*(1.-lift)*(1.-scramble)
	_notice_others(dt,speed)
	var glance := (.079*sin(clock*.94)+.095*sin(clock*.39))*idle
	lean += _ease*float(person.get("lift",0.))-.16*absf(_wall)-.17*bank
	var chest := Basis.from_euler(Vector3(lean+.014*breath,-twist*.65*(1.-reach)+yaw*.7*reach-(.50 if rifle and gun else .06)*reach-1.22*_wall+.36*_reaction+.17*_gaze+glance*.21+bank*.31*(1.-reach),-turn*.27+.18*_reaction-.060*drive.x*pace-.162*load_shift.x-bank*.22*(1.-reach)-.085*lazy))
	pose[1] = Transform3D(chest,_joint(1)+Vector3.UP*.004*breath)
	# Somebody to look at: the eyes go at once (in _dress), the head follows.
	var aside := Vector2.ZERO
	var free_head := (1.-reach)*(1.-slip)*(1.-scramble)*(1.-absf(_wall))*(1.-.6*run)*(0. if _guard>.5 else 1.)
	if _look_for>0. and free_head>.2:
		var to := sk.to_local(_look_point)-pose[1]*(bind[2]-bind[1])-Vector3(0.,.16,0.)
		aside = Vector2(clampf(atan2(to.x,maxf(to.z,.05)),-.95,.95),clampf(atan2(to.y,Vector2(to.x,to.z).length()),-.45,.45))*free_head
	_notice = lerpf(_notice,1. if aside!=Vector2.ZERO else 0.,k)
	_turned = _turned.lerp(aside,1.-exp(-4.6*dt))
	glance *= 1.-_notice
	var tuck_in := reach*(1. if rifle and gun else .25)         # cheek down toward the stock
	pose[2] = Transform3D(Basis.from_euler(Vector3(lean*.29-pitch*reach*.79-.065*recoil-.80*_turned.y+.07*tuck_in+.10*bank,yaw*reach+turn*.33+glance+.78*_turned.x+_gaze+.15*_reaction,-.024+.27*_reaction-turn*.18+.15*tuck_in-.05*lazy+.017*idle*breath)),_joint(2))
	if soldier:
		fabric.set_instance_shader_parameter("hit",st.get("flash",0.))
	# Inertial cloth lags a turn and settles a little past rest after braking.
	var acceleration := clampf((speed-_last_speed)/maxf(.001,dt),-22.,22.)
	_last_speed=speed
	var target_trail := .055+.30*pace+.20*run+.26*lift+.15*low+.024*breath+.004*acceleration
	var side_force := clampf(-.076*drive.x-.18*turn+.026*pace*beat,-.126,.126)
	var left := minf(dt,.10)
	while left>0.:
		var step := minf(left,1./90.)
		_trail_speed += ((target_trail-trail)*119.-_trail_speed*14.)*step
		trail = maxf(.008,trail+_trail_speed*step)
		_side_speed += ((side_force-_cloth_side)*108.-_side_speed*13.)*step
		_cloth_side += _side_speed*step
		left -= step
	var flutter := .005+.018*pace+.007*lift+.006*minf(1.,absf(_trail_speed))
	fabric.set_instance_shader_parameter("wind",Vector3(_cloth_side,flutter,clock))
	_size = sk.global_basis.y.length()
	_ladder = st.get("ladder",{}) if climb else {}
	_ledge = st.get("ledge",Vector3.INF) if st.get("mantle",0.)>0. else Vector3.INF
	_floor_check=st.get("plant",false) and Engine.is_in_physics_frame() and not climb
	pose[17] = Transform3D(Basis.from_euler(Vector3(trail+slip*.58,-.5*turn,.04*beat*pace)),_joint(17))
	for j in 2:
		var side := float(j*2-1)
		var i := 3+j*7
		var phase := fposmod(cycle+j*.5,1.)
		var swing := clampf((phase-contact)/(1.-contact),0.,1.)
		# Roll off the trailing toe, lift the heel behind the hips, then lower
		# the boot before it reaches the next contact. No high stepping at a walk.
		var kick := sin(PI*swing)
		var recovery := kick * (1. + .55*cos(PI*swing))
		var forward := 1. - 2.*minf(1.,phase/contact) + 2.*smoothstep(.02,.96,swing)
		forward -= .21 * sin(TAU*swing)
		var lateral := absf(drive.x)
		var foot := Vector3(side*(.124+.071*low+.056*lateral+.039*shuffle),.098,side*.084*(1.-pace))
		foot += Vector3(.061*side,0.,.092*side)*_braced
		var loose := maxf(0.,lazy*-side)                            # the leg with no weight on it
		foot += Vector3(side*.020+.030*lazy,0.,float(person.get("step",0.)))*Vector3(loose,0.,loose)
		foot.z -= side*.06*absf(lazy)
		var step_dir := Vector3(drive.x*(.82+.17*shuffle),0.,drive.z)
		foot.z += side*drive.x*.129*pace
		foot += pace*step_dir*(forward*travel-.052*_jog)
		var lift_height := .059 + (.128*_jog+.081*dash)*(1.-.65*lateral)
		foot.y += pace * recovery * lift_height
		foot.x = side*maxf(.075-.051*shuffle,foot.x*side)
		var front := side*_lead
		var tuck := clampf(.68+.39*_flight,0.,1.)
		foot = foot.lerp(Vector3(side*.148,.113+(.213+.098*front)*tuck,.316*front*tuck-.077),lift)
		if absf(_wall)>.01: foot = foot.lerp(Vector3(side*.15+.10*_wall,foot.y,0.).rotated(Vector3.UP,-1.02*_wall)+Vector3(0.,0.,.10),absf(_wall)*(1.-pace))
		var slide_foot := Vector3(-.125,.085,.905) if j==0 else Vector3(.270,.100,.330)
		foot = foot.lerp(slide_foot,bank)
		foot = foot.lerp(Vector3(side*.166,.36+.214*beat*side,.235),scramble)
		if _ladder:
			# Each sole stands on its own rung and steps up two at a time, the other foot between.
			var r := _rung(.03,1-j)
			foot = foot.lerp(Vector3(side*.105,maxf(r.x,-float(_ladder.feet)-.02)/_size+.118,_ladder.gap/_size-.115-.10*r.y),scramble)
		var toe := (.26+.54*_jog+.18*dash)*recovery*pace*drive.z+.29*lift
		toe -= .14*pace*smoothstep(.66,1.,forward)*drive.z
		toe = lerpf(toe,-.62 if j==0 else .035,bank)
		# Hold the stance foot in world space until toe-off. Release early
		# on a pivot or when the body is pulled out of reach by a step.
		var support := _floor_check and phase<contact and pace>.24 and not climb and lift<.1 and slip<.1
		if support:
			if not _plants[j].is_finite():
				_plants[j] = sk.to_global(foot)
			var lock := sk.to_local(_plants[j])
			lock.y = foot.y
			var pin := (1.-smoothstep(.66,1.,phase/contact))*(1.-smoothstep(.13,.32,lock.distance_to(foot)))
			foot = foot.lerp(lock,pin)
		else:
			_plants[j] = Vector3.INF
		# Track the two soles independently on steps, creek banks and ramps.
		var offset := 0.
		var up := Vector3.UP
		if _floor_check:
			var origin := sk.to_global(Vector3(foot.x,0,foot.z))
			_floor_ray.from=origin+Vector3.UP*.46
			_floor_ray.to=origin-Vector3.UP*.42
			var hit := sk.get_world_3d().direct_space_state.intersect_ray(_floor_ray)
			if not hit.is_empty() and hit.normal.y>.57:
				offset=clampf(hit.position.y-origin.y,-.14,.33)
				up=sk.global_basis.inverse()*hit.normal
				offset /= sk.global_basis.y.length()
		var follow := 1.-exp(-32.*dt)
		_ankle[j]=lerpf(_ankle[j],offset,follow)
		_slope[j]=_slope[j].lerp(up,follow).normalized()
		# Pivot at the heel on landing and the let the toe settle through contact.
		foot.y += maxf(0., -.078*sin(toe)) * (1.-bank)
		foot.y+=_ankle[j]*(1.-lift)*(1.-slip)
		var sole:=Basis(Quaternion(Vector3.UP,_slope[j]))
		sole=sole.slerp(Basis.IDENTITY,clampf(kick+lift+slip,0.,1.))
		var pole := Vector3(side*(.095+low*.27),.07,1)
		pole = pole.lerp(Vector3(side*.44,1.,.24),bank)
		var toe_yaw := .095*side+.32*drive.x*pace+(.43*bank if j==1 else 0.)+loose*side*float(person.get("out",0.))-.9*_wall*(1.-pace)
		_solve(i,foot,pole,sole*Basis.from_euler(Vector3(toe,toe_yaw,0)))
		var hem := maxf(trail*.89,-foot.z*1.23)+.82*slip
		# Low down, the tails spread out behind instead of sinking through the floor.
		var drape := clampf((_joint(i+6).y-.035)/_tails,0.,1.)
		hem = maxf(hem,acos(drape)*1.02)
		pose[i+6] = Transform3D(Basis.from_euler(Vector3(hem,-turn*.4,side*(.012+low*.28))),_joint(i+6))
	_arms(aim,pace,beat,recoil,reload_weight,scramble)
	if _knock: _knock.blend(dt)
	else:
		_act(dt,speed,low)
		# Contact with props is solved after locomotion, before clothes and attachments.
		if st.has("work_pose"): st.work_pose.apply(self,dt)
		var eyes := aim
		if _look_for>0. and reach<.4: eyes = (sk.to_local(_look_point)-pose[2]*Vector3(0.,.14,.05)).normalized()
		_dress(dt,eyes)
	apply_pose()

## Gestures, the idle performances between them, and the cane.
func _act(dt: float, speed: float, low: float) -> void:
	var busy := reach>.15 or lift>.3 or slip>.1 or scramble>.2 or low>.3 or _reload_phase>.01 or _draw>.1 or _flinch_now>.1
	if acting:
		# Only dismount releases the saddle pose, including over uneven ground.
		if gesture!="ride" and (busy or (speed>2.6 and not acting.hold)): acting.stop()
		if not acting.apply(self,dt): _end_gesture()
	elif idles and not person.is_empty() and dt>0. and not busy and speed<.15 and _guard<.3 and _tuck<.1:
		_idle_for += dt
		if _idle_for>_next_idle:
			var list: Array = person.idles
			var pick := randi()%list.size()
			_next_idle = float(person.often)*(.6+.9*randf())
			play_gesture(list[pick])
	else: _idle_for = 0.
	# He carries a cane when he carries no gun.
	var strolls: bool = gun==null and String(sk.get_meta("name",""))=="player" and not busy and speed<4.2 and not (acting and (acting.g.has("L") or acting.g.has("tool")))
	if strolls and _cane==null and ResourceLoader.exists(Gestures.PROPS.cane):
		_cane = load(Gestures.PROPS.cane).instantiate()
		sk.add_child(_cane)
	if _cane:
		_cane.visible = strolls
		if strolls: _stroll(dt)

## The cane's tip rests on the ground beside his left foot and swings along as he walks.
func _stroll(_dt: float) -> void:
	var beat := sin(cycle*TAU)
	var top := Vector3(.335,.845,.115+.05*stride*beat)
	var lean := Basis.from_euler(Vector3(-.10-.35*stride*(beat*.5+.35),0.,.05))
	var b := hand_basis(1.,lean*Vector3(-.55,-.80,.15),lean*Vector3(-.30,-.10,.95))
	var bar := top+lean*Vector3(0.,.030,0.)
	var wrist := bar-b*Vector3(-(.0205*fist+.010),-.080,.012)
	_solve(13,wrist,Vector3(.45,-.6,-.7),b)
	close_hand(1,b,.9,.9,.030)
	_cane.transform = Transform3D(lean,top)

func _stow() -> void:
	if _cane: _cane.visible = false
	if is_instance_valid(_banana): _banana.visible = false
	if _drum: _drum.transform = _drum_home

## Puts a feeling on the face (see MOODS) for some seconds; 0 keeps it until set_mood("").
func set_mood(which: String, seconds := 0.) -> void:
	mood = which
	_mood_left = seconds if seconds > 0. else INF

func _feeling() -> String:
	if _knock: return "dizzy" if _knock.phase != 2 or _knock.t < 1. else "pleased"
	if mood != "": return mood
	if grin != "": return grin
	if absf(_reaction) > .25 or _flinch_now > .12: return "hurt"
	if _land_now > .55: return "alarm"
	if reach > .5 or run > .6 or scramble > .5: return "effort"
	return String(sk.get_meta("mood","calm"))

## Face, hat, coat tails, and the joints that keep shoulders, elbows and knees round.
func _dress(dt: float, look := Vector3.ZERO) -> void:
	if _extra.is_empty(): return
	var head := pose[2]
	var at := sk.to_global(head*Vector3(0.,.12,0.))
	if dt>.0:
		var moved := (at-_head_at)/dt if _head_at.is_finite() else Vector3.ZERO
		if moved.length()>30.: moved=_head_speed
		var kick := (moved-_head_speed).limit_length(3.)
		_head_speed = moved
		_lag_speed -= kick*.42
		var left := minf(dt,.1)
		while left>0.:
			var step := minf(left,1./90.)
			_lag_speed += (-_lag*260.-_lag_speed*9.5)*step
			_lag += _lag_speed*step
			left -= step
		_lag = _lag.limit_length(.075)
		_mood_left -= dt
		if _mood_left <= 0.: mood = ""
		var feeling: Dictionary = portrait_expression if not portrait_expression.is_empty() else _moods.get(_feeling(),{})
		var ease_in := 1.-exp(-11.*dt)
		for key in _face: _face[key] = lerpf(_face[key],feeling.get(key,0.),ease_in)
		if cloth: cloth.step(self,dt)
	_head_at = at
	var l := (sk.global_basis*head.basis).orthonormalized().inverse()*_lag
	var talk := maxf(0.,sin(clock*17.)*sin(clock*5.3)+.25)*.16 if portrait_expression.is_empty() and _feeling()=="talking" else 0.
	var droop: float = _knock.droop if _knock else 0.
	for key: String in _extra:
		var b := Basis.IDENTITY
		var shift := Vector3.ZERO
		var i: int = _extra[key]
		var p := sk.get_bone_parent(i)
		match key:
			"Lids": b = Basis(Vector3.RIGHT,clampf(maxf(1.28*_blink,1.28*_face.lid),-.16,1.28))
			"Brow": shift = Vector3(0.,.0035*_breathing+_face.brow,0.)
			"RBrow": shift = Vector3(0.,.0035*_breathing+_face.brow+_face.skew,0.); b = Basis(Vector3.BACK,_face.tilt)
			"LBrow": shift = Vector3(0.,.0035*_breathing+_face.brow-_face.skew*.4,0.); b = Basis(Vector3.BACK,-_face.tilt)
			"Jaw": b = Basis(Vector3.RIGHT,(_face.jaw+talk)*float(sk.get_meta("jaw",1.)))
			"RMouth": shift = Vector3(-_face.wide,_face.up,-absf(_face.wide)*.4)
			"LMouth": shift = Vector3(_face.wide,_face.up,-absf(_face.wide)*.4)
			"Tongue": b = Basis(Vector3.RIGHT,_face.tongue*.35); shift = Vector3(.006*_face.tongue,.004*_face.tongue,.034*_face.tongue)
			"RStache": b = Basis.from_euler(Vector3(0.,-l.z*1.9,-l.y*4.2+l.x*1.2+droop))
			"LStache": b = Basis.from_euler(Vector3(0.,l.z*1.9,l.y*4.2+l.x*1.2-droop))
			"Hat":
				if hat_at != null: pose[i] = hat_at; continue
				shift = Vector3(0.,maxf(0.,l.y)*.18,0.)
			"Crest": b = Basis.from_euler(Vector3(l.z*3.6,0.,-l.x*3.6))
			"Bugle":
				if bugle_at != null: pose[i] = bugle_at; continue
			"Parrot":
				var flap: float = _knock.parrot(dt) if _knock else 0.
				b = Basis.from_euler(Vector3(l.z*2.2+.05*sin(clock*5.1)*reach,.30*sin(floor(clock*.8)*3.7)+flap*sin(clock*3.),-l.x*2.2+.045*sin(clock*2.1)+flap*.4*sin(clock*31.)))
				shift = Vector3(.1*sin(clock*3.)*flap,.62*flap+.04*flap*sin(clock*23.),.1*cos(clock*3.)*flap)
				if flap > .001:   # up and away from whatever he is sitting on
					pose[i] = Transform3D(Basis.IDENTITY.slerp(pose[p].basis.orthonormalized(),1.-flap)*b,pose[p]*(bind[i]-bind[p])+shift); continue
			"RTail","LTail":
				if cloth:
					pose[p].basis = cloth.bend[2 if key=="LTail" else 0]
					pose[i] = Transform3D(cloth.bend[3 if key=="LTail" else 1],pose[p]*(bind[i]-bind[p])); continue
			"RCap","LCap","RElbow","LElbow","RKnee","LKnee":
				var c: int = {"RCap": 6,"LCap": 13,"RElbow": 7,"LElbow": 14,"RKnee": 4,"LKnee": 11}[key]
				pose[i] = Transform3D(pose[p].basis.orthonormalized().slerp(pose[c].basis.orthonormalized(),.5),pose[c].origin); continue
		pose[i] = pose[p]*Transform3D(b,bind[i]-bind[p]+shift)
	if look!=Vector3.ZERO:
		var to := head.basis.inverse()*look
		var want := Vector2(clampf(to.x,-.8,.8),clampf(to.y,-.8,.8))*.30
		# Idle eyes wander in small jumps.
		want += Vector2(sin(floor(clock*.9)*12.9),.5*sin(floor(clock*.7)*7.3))*.07*(1.-reach)*(1.-_notice)
		_gaze_at = _gaze_at.lerp(want,1.-exp(-22.*dt))
		fabric.set_instance_shader_parameter("gaze",_gaze_at)

var bareheaded := false

func apply_pose() -> void:
	for i in pose.size():
		var parent := sk.get_bone_parent(i)
		sk.set_bone_pose(i,pose[parent].inverse()*pose[i] if parent>=0 else pose[i])
		if bareheaded and sk.get_bone_name(i) in ["Hat","Crest"]:
			sk.set_bone_pose_scale(i,Vector3.ONE * 0.001)

## Height of the rung a limb holds, and how far through a step up it is. `low` is the lowest the limb works,
## measured from the feet; limbs with side 0 use the even rungs and side 1 the odd ones.
func _rung(low: float, side: int) -> Vector2:
	var first: float = _ladder.get("first",.35)
	var gap: float = _ladder.get("step",.4)
	var u := (float(_ladder.feet)+low-first)/(2.*gap)-.5*side
	var n := floorf(u)
	var f := u-n
	var up := smoothstep(0.,.22,f)
	var most := float(_ladder.get("count",8))-1.
	var index := clampf(2.*n+side,-1.,most) if up<=0. else lerpf(clampf(2.*n+side,-1.,most),clampf(2.*n+2.+side,-1.,most),up)
	return Vector2(first+index*gap-float(_ladder.feet),sin(PI*up))

## Orientation of a hand from where its palm faces and where its fingers point.
func hand_basis(side: float, palm: Vector3, fingers: Vector3) -> Basis:
	var x := palm.normalized()*-side
	var y := -fingers.slide(x).normalized()
	return Basis(x,y,x.cross(y))

## Wrist position that lays the palm against a bar of some radius passing through `bar`.
func _hold(side: float, bar: Vector3, b: Basis, radius: float) -> Vector3:
	return bar-b*Vector3(-side*(.0205*fist-.003+radius),-.080,.019)

func _arms(aim: Vector3, pace: float, beat: float, recoil: float, reload_weight: float, climb: float) -> void:
	var shoulder := _joint(6)
	var prop_scale := (1.04 if rifle else 1.10) if soldier else (1.10 if rifle else 1.36)
	var front := pocket-.10                                       # a big chest pushes everything forward
	var carry := Vector3(.66,.10,.74) if rifle else Vector3(-.16,-.62,.72)
	# Counter the two steps with a small, loose swing. Keep the barrel clear
	# of the knees in a slide, relinquishing control completely on aim.
	carry.y += .034 * beat * pace
	carry = carry.lerp(Vector3(.74,.20,.64) if rifle else Vector3(-.12,-.85,.48),run)
	carry = carry.lerp(Vector3(.065,.14,.99),slip)
	if absf(aim.y) > .998 or aim == Vector3.ZERO:
		aim = Vector3(0.,clampf(aim.y,-.98,.98),.16).normalized()
	var direction := carry.normalized().slerp(aim,reach).slerp((Vector3(.50,.55,.67) if rifle else Vector3(.30,.62,.72)).normalized(),reload_weight)
	direction = direction.rotated(Vector3.RIGHT,-recoil*(.104 if rifle else .24))
	var at_side := (1.-reach)*(1.-reload_weight)*(1.-_guard)*(1.-_tuck)*(1.-climb) if soldier else 0.
	direction = direction.slerp(Vector3(-.10,-.86,.50).normalized(),at_side)
	var grip := shoulder + Vector3(-.085-girth,-.405,.215+front) + Vector3(0,.119,.05)*pace
	if rifle:
		grip = shoulder + Vector3(.055,-.235,.235+front*1.6)
	grip += pace*beat*Vector3(-.012,-.021,-.028)
	grip = grip.lerp(shoulder+Vector3(.026,-.12,.318),slip)
	# Aiming: the butt sits in the shoulder pocket and everything else follows from that; a revolver comes
	# up in front of the breastbone where both hands can reach it.
	var lift_up := Vector3.UP.slide(aim).normalized()
	var rest := shoulder+pose[1].basis*Vector3(.030,.018,pocket)
	var hold := rest+aim*.333*prop_scale+lift_up*.040*prop_scale if rifle else shoulder+pose[1].basis*Vector3(.105,0.,0.)+aim*.435+lift_up*.055
	hold -= aim*.071*recoil
	var ready := shoulder+(Vector3(.10,-.15,.315+front) if rifle else Vector3(.115,-.085,.330+front))
	grip = grip.lerp(hold,reach).lerp(ready,reload_weight)
	grip += Vector3(.035*_reaction,-.072*absf(_reaction),-.035*absf(_reaction))
	grip = grip.lerp(shoulder+Vector3(-.085-girth,-.462,.145+.047*pace*beat+front*.4),at_side)
	var g := Transform3D.IDENTITY
	if gun:
		var load_beat := sin(smoothstep(.40,.62,_reload_phase)*PI)*reload_weight
		grip+=Vector3(0.,-.012*load_beat,-.018*load_beat)
		grip=grip.lerp(shoulder+Vector3(-.067-girth,-.42,.025),_draw)
		# In cover: muzzle up beside the cheek, on the side away from the wall.
		var tucked := _tuck*(1.-reach)*(1.-reload_weight)
		var up_cheek := Vector3(.10,-.02,.270+front) if not rifle else Vector3(.095,-.16,.24+front)
		grip = grip.lerp(shoulder+pose[1].basis*up_cheek,tucked)
		direction = direction.slerp((pose[1].basis*Vector3(.10,.97,.20)).normalized(),tucked)
		var to_focus:=(_aim_local-grip).normalized()
		if to_focus.dot(direction)>.72 and absf(to_focus.y)<.998:
			direction=direction.lerp(to_focus,reach*(1.-reload_weight)*(1.-recoil)).normalized()
		direction=direction.slerp(Vector3(-.23,-.81,.54).normalized(),_draw)
		gun.visible = climb < .48
		var top := Vector3.UP if absf(direction.y)<.985 else Vector3(0.,0.,-1.)
		# Pointing up by the cheek the sights face back at him.
		top = top.lerp(pose[1].basis*Vector3(0.,.25,-1.),smoothstep(.3,.95,direction.y)).lerp(Vector3(0.,.35,1.),smoothstep(.55,.98,-direction.y)).normalized()
		g = Transform3D(Basis.looking_at(direction,top),grip)
		gun.transform = Transform3D(g.basis.scaled(Vector3.ONE*prop_scale),grip)
	_load_gun(reload_weight,g,prop_scale)
	for j in 2:
		var side := float(j*2-1)
		var i := 6+7*j
		# Swing from the shoulder. The elbow stays folded as the upper arm
		# travels back and the wrist follows a few frames behind on an arc.
		var phase := TAU * cycle
		var swing := cos(phase) * side * pace
		var follow := cos(phase - .38) * side * pace
		var pump := _jog * pace
		var upper_angle := -.14 - .19*pump + (.34 + .13*pump + .09*run)*swing
		var lower_angle := .43 + .91*pump + (.34 + .22*pump)*follow
		var upper := Vector3(side*(.16+.17*lift+girth*2.6),-cos(upper_angle),sin(upper_angle))
		var lower := Vector3(-side*(.12*pump+.105*swing-girth*.8),-cos(lower_angle),sin(lower_angle))
		var elbow := upper.normalized() * bind[i].distance_to(bind[i+1])
		var wrist := lower.normalized() * bind[i+1].distance_to(bind[i+2])
		var hand := _joint(i) + elbow + wrist + Vector3(side*.08,.16,0.)*lift
		var palm := Basis.from_euler(Vector3(-lower_angle+.12,.14*side*pump,.08*side))
		# Follow the natural elbow plane until a grip, brace or vault takes over.
		var free := (1.-lift)*(1.-slip)*(1.-climb)*stride
		if gun:
			free *= 0. if j==0 or rifle else (1.-reach)*(1.-reload_weight)
		var pole := Vector3(.32*side,-.85,-.75).lerp(elbow.normalized(),free)
		var curls := [.19+.37*pace+(.21*(1.-stride) if j==0 and not gun else 0.),0.,0.]
		var gripping := 0.
		# Sliding: the right arm trails for balance (or keeps the gun up), the left hand saves the hat.
		if slip>.01:
			if j==0: hand = hand.lerp(Vector3(-.50,.62,-.10),slip); palm = palm.slerp(hand_basis(side,Vector3(0.,-1.,.1),Vector3(-.8,0.,.5)),slip)
			else:
				var head := pose[2]
				var b := hand_basis(side,head.basis*Vector3(-.80,-.45,-.40),head.basis*Vector3(-.50,.40,.78))
				var brim := head*(Vector3(.168,1.815,.070)-bind[2])
				hand = hand.lerp(brim-b*Vector3(-side*.030*fist,-.105,.018),slip)
				palm = palm.slerp(b,slip)
				pole = pole.lerp(Vector3(1.,-.05,.25),slip)
		if gun and j==0:
			# Palm on the wood, trigger finger along the guard until he aims.
			var b := g.basis*(hand_basis(side,Vector3(-.80,-.10,-.58),Vector3(.48,-.52,-.72)) if rifle else hand_basis(side,Vector3(-.90,.05,-.42),Vector3(.40,-.34,-.85)))
			var bar := g*((Vector3(0.,-.020,.088) if rifle else Vector3(0.,-.030,.034))*prop_scale)
			hand = _hold(side,bar,b,(.019 if rifle else .0165)*prop_scale)
			palm = b
			pole = Vector3(-.62,-.80,-.25).lerp(Vector3(-.30,-.5,-.85),at_side)
			gripping = 1.
		elif gun:
			var b: Basis
			var at: Vector3
			if rifle:
				b = g.basis*hand_basis(side,Vector3(.50,.86,0.),Vector3(.78,-.45,-.42))
				at = _hold(side,g*(Vector3(0.,.004,-.190)*prop_scale),b,.0235*prop_scale)
			else:
				# The left hand closes over the fingers of the right.
				b = g.basis*hand_basis(side,Vector3(.86,.12,.28),Vector3(.20,-.28,-.92))
				at = _hold(side,g*(Vector3(0.,-.048,.020)*prop_scale),b,.0165*prop_scale+.026*fist)
			var weight := (1.-at_side if rifle else maxf(reach,_tuck*.93))*(1.-_draw)*(1.-slip)*(1.-reload_weight)
			hand = hand.lerp(at,weight)
			palm = palm.slerp(b,weight)
			pole = pole.lerp(Vector3(.55,-.85,-.10),weight)
			gripping = weight
			if reload_weight>0.:
				var work := _loading_hand(g,prop_scale)
				hand = hand.lerp(work[0],reload_weight)
				palm = palm.slerp(work[1],reload_weight)
				pole = pole.lerp(Vector3(.75,-.65,-.15),reload_weight)
				curls[0] = lerpf(curls[0],work[2],reload_weight)
		elif j==0:
			# Empty-handed: the right arm hangs as loosely as the left, a touch further
			# forward so the two sides do not mirror each other.
			var rest_ := (1.-stride)*(1.-lift)*(1.-climb)*(1.-slip)
			hand += Vector3(-.012,.018+.004*sin(clock*1.3),.042)*rest_
		if person.has("hang"): hand += person.hang[j]*_ease*(1.-climb)
		if climb>.01:
			if _ladder:
				var b := hand_basis(side,Vector3(0.,-.25,1.),Vector3(0.,.95,.30))
				var r := _rung(1.12,j)
				var at := _hold(side,Vector3(side*.135,r.x/_size,_ladder.gap/_size),b,.026)+Vector3(0.,0.,-.07*r.y)
				hand = hand.lerp(at,climb); palm = palm.slerp(b,climb); pole = pole.lerp(Vector3(side*.8,-.75,-.2),climb)
				gripping = maxf(gripping,climb*(1.-r.y))
			elif _ledge.is_finite():
				# Both palms flat on the top, elbows out, pushing until the legs are over.
				var b := hand_basis(side,Vector3(0.,-1.,.05),Vector3(-side*.35,0.,.95))
				var top := sk.to_local(_ledge)+Vector3(side*.21,0.,.05)
				var plant := climb*(1.-smoothstep(.80,.98,_vault))*smoothstep(.62,.80,top.y)
				hand = hand.lerp(top+Vector3(side*.02,.030*fist,-.055),plant); palm = palm.slerp(b,plant); pole = pole.lerp(Vector3(side,.35,-.5),plant)
				curls[0] = lerpf(curls[0],.02,plant); gripping *= 1.-plant
			else:
				hand = hand.lerp(_joint(i)+Vector3(side*.024,.194-.236*beat*side-.54*_vault,.298-.138*_vault),climb)
		_solve(i,hand,pole,palm)
		_curls[j] = [curls[0],gripping,recoil]
		refinger(j)

## Puts the fingers back the way _arms left them, after something moved the hand.
func refinger(j: int) -> void:
	var palm := pose[8+7*j].basis
	fingers_pose(j,palm,_curls[j][0],_curls[j][2])
	if _curls[j][1]>.01: close_hand(j,palm,_curls[j][1],(.16+.14*reach+.16*float(_curls[j][2])) if gun and j==0 else 1.)

## Closes a hand round a bar: three fingers and the thumb by `amount`, the first finger by `pointer`.
func close_hand(j: int, palm: Basis, amount: float, pointer: float, radius := .022) -> void:
	var side := float(j*2-1)
	var fingers := 20+6*j
	var ease_in := clampf(amount,0.,1.)
	var knuckle := lerpf(_curls[j][0],1.06,ease_in)
	var tips := lerpf(.15+.8*float(_curls[j][0]),1.50-(radius-.022)*18.,ease_in)
	pose[18+j] = Transform3D(palm*Basis(Vector3.BACK,-side*knuckle),_joint(18+j))
	pose[fingers] = Transform3D(palm*Basis(Vector3.BACK,-side*knuckle*lerpf(1.,pointer,ease_in)),_joint(fingers))
	# The thumb folds across the top.
	pose[fingers+1] = Transform3D(palm*Basis(Vector3.UP,-side*.85*ease_in)*Basis(Vector3.BACK,side*.30*ease_in),_joint(fingers+1))
	for digit in 4:
		var base := pose[fingers if digit==0 else 18+j].basis
		pose[fingers+2+digit] = Transform3D(base*Basis(Vector3.BACK,-side*tips*(lerpf(1.,pointer,ease_in) if digit==0 else 1.)),_joint(fingers+2+digit))

## First finger out straight, for pointing.
func straight(j: int, palm: Basis, amount: float) -> void:
	var fingers := 20+6*j
	pose[fingers].basis = pose[fingers].basis.orthonormalized().slerp(palm.orthonormalized(),amount)
	pose[fingers+2] = Transform3D(pose[fingers+2].basis.orthonormalized().slerp(palm.orthonormalized(),amount),_joint(fingers+2))

## Reloading: the drum swings out (or the tray lies open), a banana comes up from the hip, goes in,
## and the hand slaps it shut.
func _load_gun(weight: float, g: Transform3D, size: float) -> void:
	var t := _reload_phase
	if _drum:
		var open := smoothstep(.06,.18,t)*(1.-smoothstep(.70,.76,t)) if weight>0. else 0.
		_drum.transform = Transform3D(Basis(Vector3.BACK,open*.9+smoothstep(.70,.80,t)*TAU*.5),Vector3(-.052*open,-.014*open,.004*open))*_drum_home if open>.001 or (weight>0. and t>.7) else _drum_home
	var showing := weight>0. and t>.22 and t<.635 and gun!=null
	if showing and _banana==null:
		_banana = load("res://assets/models/weapons/banana_shot.glb").instantiate()
		sk.add_child(_banana)
	if _banana: _banana.visible = showing

## Where the loading hand is: [wrist, orientation, finger curl].
func _loading_hand(g: Transform3D, size: float) -> Array:
	var t := _reload_phase
	var hip := pose[0]*Transform3D(Basis.IDENTITY,-bind[0])
	# Stations for the pinched banana, then for the flat of the hand.
	var mouth := Vector3(0.,.066,-.080) if rifle else Vector3(-.052,.052,.0)
	var away := Vector3(-.03,.135,.02) if rifle else Vector3(-.085,.085,.085)
	var pouch := hip*Vector3(.205+girth,.985,.085)
	var show := g*((mouth+away)*size)
	var home := g*(mouth*size)
	var shut := g*((Vector3(-.030,.080,-.02) if rifle else Vector3(-.048,.050,-.030))*size)
	var spot := pouch.lerp(show,smoothstep(.27,.44,t)).lerp(home,smoothstep(.47,.60,t)).lerp(show.lerp(shut,.2)+g.basis*Vector3(-.05,.03,0.),smoothstep(.61,.68,t)).lerp(shut,smoothstep(.69,.74,t))
	var low := hand_basis(1.,Vector3(-.75,0.,-.55),Vector3(-.1,-.95,.25))
	var up := hand_basis(1.,g.basis*Vector3(.55,-.80,-.15),g.basis*Vector3(.62,.10,-.78)) if rifle else hand_basis(1.,g.basis*Vector3(.60,-.10,-.75),g.basis*Vector3(.45,.75,-.45))
	var flat := hand_basis(1.,g.basis*(Vector3(.55,-.82,0.) if rifle else Vector3(.97,-.1,0.)),g.basis*Vector3(.2,.30,-.90))
	var b := low.slerp(up,smoothstep(.25,.42,t)).slerp(flat,smoothstep(.62,.70,t))
	var pinch := 1.-smoothstep(.61,.67,t)
	var curl := lerpf(.10,.62,pinch*smoothstep(.12,.23,t))
	var wrist := spot-b*Vector3(-lerpf(.028,.046,pinch)*fist,lerpf(-.075,-.128,pinch),.022)
	if _banana and _banana.visible:
		# Held like a cigar, then lined up with the hole it goes into.
		var line := g.basis*(Basis.IDENTITY if rifle else Basis(Vector3.UP,0.))
		var held := b*Basis(Vector3.BACK,PI*.5)*Basis(Vector3.UP,PI*.5)
		var turn_in := held.orthonormalized().slerp(line.orthonormalized(),smoothstep(.32,.44,t))
		_banana.transform = Transform3D(turn_in.scaled(Vector3.ONE*size*(.80 if rifle else .62)),spot+b*Vector3(-.004,-.012,0.))
	return [wrist,b,curl]

func fingers_pose(j: int, palm: Basis, curl: float, recoil: float) -> void:
	var side := float(j*2-1)
	var fingers := 20+6*j
	pose[18+j] = Transform3D(palm*Basis(Vector3.BACK,-side*curl),_joint(18+j))
	var pointer := curl*.86+.094*recoil
	pose[fingers]=Transform3D(palm*Basis(Vector3.BACK,-side*pointer),_joint(fingers))
	pose[fingers+1]=Transform3D(palm*Basis(Vector3.UP,-side*.61*curl),_joint(fingers+1))
	for digit in 4:
		var tip := fingers+2+digit
		var base := pose[fingers if digit==0 else 18+j].basis
		var bend := .15+(.78+.074*digit)*(pointer if digit==0 else curl)
		pose[tip]=Transform3D(base*Basis(Vector3.BACK,-side*bend),_joint(tip))
