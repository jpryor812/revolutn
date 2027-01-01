extends CharacterBody3D
## The survivor: third-person controller with a fast arcade feel (docs/movement-spec.md).
## Run by default, sprint on stamina, snappy jumps with coyote time and jump buffering,
## crouch, slide, mantle, over-the-shoulder camera, aim down sights and hitscan shooting.
## Input is read into `intent` each frame, so tests can drive the character directly.

signal fired(hit: Dictionary)
signal hit_target(target: Object, damage: float)

const Content = preload("res://scripts/core/content.gd")
const CombatData = preload("res://scripts/combat/combat_data.gd")
const HealthScript = preload("res://scripts/combat/health.gd")
const WallDamage = preload("res://assets/fx/wall_damage.gd")
const Fx = preload("res://scripts/fx/fx.gd")
const Bananas = preload("res://scripts/fx/banana_fx.gd")
const Knockout = preload("res://scripts/town/knockout.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")
const CoverSpot = preload("res://scripts/combat/cover_spot.gd")
const Focus = preload("res://scripts/combat/focus.gd")
const Pad = preload("res://scripts/core/gamepad.gd")

signal died_signal

# ---------------------------------------------------------------- tuning
const JOG_SPEED := 5.2
const SPRINT_SPEED := 7.4
const WALK_SPEED := 2.6
const CROUCH_SPEED := 2.6
const BACKPEDAL_SCALE := 0.8
const GROUND_ACCEL := 68.0
const GROUND_DECEL := 62.0
const AIR_ACCEL := 14.0
const GRAVITY := 26.0
const FALL_GRAVITY_SCALE := 1.15
const TERMINAL_FALL := 45.0
const JUMP_VELOCITY := 8.2
const COYOTE_TIME := 0.12
const JUMP_BUFFER := 0.12

const STAMINA_MAX := 100.0
const STAMINA_DRAIN := 12.0
const STAMINA_REGEN := 22.0
const STAMINA_REGEN_DELAY := 1.0
## After a fight that runs past 2am, stamina refills 25% slower the next day.
const TIRED_REGEN := 0.75
const STAMINA_RESUME := 25.0

const RIDER_SCALE := 1.05
const STAND_HEIGHT := 1.88 * RIDER_SCALE
const CROUCH_HEIGHT := 1.2
const CAPSULE_RADIUS := 0.28 * RIDER_SCALE
const SLIDE_MIN_SPEED := 6.5
const SLIDE_BOOST := 9.2
const SLIDE_FRICTION := 5.5
const SLIDE_SLOPE_ACCEL := 14.0
const SLIDE_MAX_SPEED := 14.0
const SLIDE_END_SPEED := 3.0
const SLIDE_COOLDOWN := 0.6
const SLIDE_STEER := 1.5

const MANTLE_MIN := 0.5
const MANTLE_MAX := 2.1
const MANTLE_REACH := 0.75
const MANTLE_TIME := 0.32

const CAM_HEIGHT := 1.79
const CAM_DISTANCE := 2.7  # 20% closer than the first pass (3.4)
const CAM_SHOULDER := 0.52
const CAM_FOV := 70.0
const SPRINT_FOV := 76.0
const ADS_DISTANCE := 1.50
# Dolly along the camera ray. Moving the shoulder sideways on zoom used to
# walk a close target off-centre by 10 cm even when the mouse was still.
const ADS_SHOULDER := CAM_SHOULDER
const DRAW_TIME := .225
const PRESS_BUFFER := .10
const ADS_FOV := 52.0
const MOUSE_SENS := 0.0025
const ADS_SENS_SCALE := 0.91  # multiplier on the tangent ratio at full zoom
# Controller look: radians per second at full tilt, a curve so small tilts aim finely,
# and a boost that builds while the stick is held all the way over (for fast turns).
const PAD_YAW_SPEED := 3.0
const PAD_PITCH_SPEED := 2.1
const PAD_CURVE := 1.7
const PAD_BOOST := 1.7
const PAD_BOOST_DELAY := 0.3
const PAD_BOOST_RAMP := 0.4
const PAD_ADS_SCALE := 0.84
# Aim assist (controller only): look slows down while the crosshair is on an alien.
const ASSIST_SLOWDOWN := 0.5
const ASSIST_RADIUS := 0.9   # metres around the alien's body
const ASSIST_RANGE := 90.0

const HIP_SPREAD := 2.2
const ADS_SPREAD := 0.35
const MOVE_SPREAD_SCALE := 1.6
const AIR_SPREAD_SCALE := 2.5
const CROUCH_SPREAD_SCALE := 0.7
const BLOOM_PER_SHOT := 0.8
const BLOOM_DECAY := 6.0
const FIRST_SHOT_PAUSE := 0.4
const RECOIL_KICK := 0.012
const RECOIL_RECOVER := 8.0
# Placeholder conversion of the sheet's 1-5 ratings (see docs/movement-spec.md).
const DAMAGE_BY_RATING := [0.0, 12.0, 20.0, 30.0, 42.0, 58.0]
const RATE_BY_RATING := [0.0, 0.9, 1.6, 2.6, 5.0, 9.0]
# Player sidearm can reach across the yard and into the cut. Keep the
# centre ray precise and leave AI engagement ranges independent.
const REVOLVER_RANGE := 90.0
const RANGE_BY_RATING := [0.0, 20.0, 40.0, 75.0, 130.0, 220.0]
const STARTING_WEAPON := "38_revolver"
const STARTING_RESERVE := 36
const RIFLE_ADS_FOV := 40.0
const WeaponModels = preload("res://scripts/combat/weapon_models.gd")
const RanchLayout = preload("res://scripts/world/ranch_layout.gd")
const StepUp = preload("res://scripts/core/step_up.gd")
## Ledges up to about knee height are walked up; anything taller needs a jump.
const STEP_HEIGHT := 0.5
var _step_visual := 0.0

# ---------------------------------------------------------------- state
var active := false
var use_device_input := true
## What the player wants this frame. Filled from the keyboard/mouse, or by tests.
var mounted := false      # working a Peel turret (peel_turrets.gd): no walking, jumping or own gun
var intent := {"move": Vector2.ZERO, "sprint": false, "jump": false, "jump_held": false,
	"cover": false, "crouch_hold": false, "crouch_toggle": false, "aim": false, "fire": false, "reload": false,
	"focus": false, "mark": false,
	"swap": -1}  # -1 nothing, 0-2 pick that favorite, 99 next favorite, 98 previous
var build_mode: Node  # set by main; no shooting while building
var hud: CanvasLayer  # optional

var health: Node  # scripts/combat/health.gd
var focus: Node   # scripts/combat/focus.gd: slow motion and marked shots
var _tap_focus := false
var _tap_mark := false
var dead := false             # knocked out, really: nobody dies in Platanera
## Pressing Enter while knocked out calls this (the story wakes you in the plaza).
var on_wake := Callable()
## Both arms round a crate (town_world.gd): no sprinting, hands busy.
var burdened := false
var _knock: Node3D
var spawn_point := Vector3.ZERO
## Standing head zone starts this far above the feet (crouched: CROUCH_HEAD).
const STAND_HEAD := 1.55 * RIDER_SCALE
const CROUCH_HEAD := 0.95

var stamina := STAMINA_MAX
var stamina_locked := false
var sprinting := false
var crouching := false
var cover: CoverSpot
var _cover_slide := 0.0
var _cover_sprint_latch := false
var peeking := false
var _tap_cover := false
var _cover_press := false
var _cover_stall := 0.
var _cover_pose := 0.
var tired := false
var exhausted := false
## 0..1 knee dip right after landing, scaled by how hard you came down.
var _land_impact := 0.0
var _skid_timer := 0.
const DustBurst = preload("res://assets/fx/burst.gd")
## Camera shake, 0..1 (felt as its square, so small hits stay subtle).
var _shake := 0.0
var _hurt_side := 0.
var _hurt_left := 0.
var _stride_roll := 0.
var _damage_edges: ShaderMaterial
var _step_dist := 0.0
var _last_yaw := 0.0
## Screenshot/debug: launch with -- --force-aim to hold aim down sights.
var _force_aim := "--force-aim" in OS.get_cmdline_user_args()
var crouch_toggled := false
var sliding := false
var aiming := false
var mantling := false
var last_landing_speed := 0.0
var _regen_wait := 0.0
var _coyote := 0.0
var _buffer := 0.0
var _slide_cooldown := 0.0
var _was_on_floor := true
var _fall_speed := 0.0
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO
var _mantle_t := 0.0
var _jump_key_last := false
var _crouch_key_last := false
var _reload_key_last := false
var load_emplacement:=Callable()
var _pad_last := {}          # button/trigger -> was down last frame
var _pad_sprint := false     # L3 toggles sprint
var _pad_full_tilt := 0.0
## "mouse" or "pad": whichever was used last. Aim assist only helps the controller.
var last_input := "mouse"

var weapon := {}
var mag := 0
## Spare rounds by caliber (".38", ".30"), shared by every gun that takes them.
var ammo := {}
## Rounds for the gun in hand (a view of `ammo`).
var reserve: int:
	get:
		return int(ammo.get(String(weapon.get("ammo", "")), 0)) if not weapon.is_empty() else 0
	set(value):
		if not weapon.is_empty():
			ammo[String(weapon.get("ammo", ""))] = maxi(value, 0)
## Guns carried: [{"id", "mag"}]. `slot` is the one in hand (-1 = empty hands).
var weapons: Array = []
var slot := -1
## The quick selector: up to three gun ids ("" = empty). 0 steps forward through them, 9 back,
## 1-3 pick one. New guns fill empty places; the inventory screen (P) changes them.
const FAVORITE_SLOTS := 3
var favorites: Array = ["", "", ""]
## Set before adding to the tree to start with empty hands (the real game: your guns are
## in the ranch house). Tests leave it off and start with the revolver.
var start_unarmed := false
var bloom := 0.0
var _fire_cooldown := 0.0
var _reload_left := 0.0
var _since_shot := 10.0
var _recoil := 0.0
var _fire_held_last := false
var _draw_left := 0.0
var _trigger_down := false
var _slide_age := 0.0
var _shoulder_probe := PhysicsShapeQueryParameters3D.new()
var _death_tween: Tween
var _assist := 1.0
var _press_left := 0.0
var _trigger_latched := false  # the click that placed a piece is still held: it must not become a shot
var _tap_jump := false
var _tap_crouch := false

# ---------------------------------------------------------------- nodes
var player_camera: Camera3D
var orbit: Node3D
var first_person:=false:
	set(on):
		if first_person==on: return
		first_person=on
		if body_pivot: body_pivot.visible=not on
var _first_gun:Node3D
var _first_id:=""
var spring: SpringArm3D
var collider: CollisionShape3D
var capsule: CapsuleShape3D
var visual: Node3D
## The same well-dressed entrepreneur returns on respawn.
const BODIES := [{"name":"Entrepreneur", "path":"res://assets/models/characters/cast/player.scn"}]
var body_index := -1
var body_model: Node3D
var body_pivot: Node3D
## Shared motion controller for the Frontier skeleton.
var rig: Node3D
var torso: Node3D
var head: Node3D
var left_arm: Node3D
var right_arm: Node3D
var left_leg: Node3D
var right_leg: Node3D
var left_knee: Node3D
var right_knee: Node3D
var phase := 0.0
var idle_time := 0.0
var pace := 0.0
var crouch_amount := 0.0
var mats := {}


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(48.0)
	floor_constant_speed = true
	collider = CollisionShape3D.new()
	capsule = CapsuleShape3D.new()
	capsule.radius = CAPSULE_RADIUS
	capsule.height = STAND_HEIGHT
	collider.shape = capsule
	collider.position.y = STAND_HEIGHT * 0.5
	add_child(collider)
	visual = _pivot(self, "RangerVisual", Vector3.ZERO)
	var pick := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--body="):
			pick = int(arg.trim_prefix("--body="))
	if "--placeholder-body" in OS.get_cmdline_user_args() or not set_body(pick):
		_build_survivor()
	orbit = Node3D.new()
	orbit.name = "CameraOrbit"
	orbit.position = Vector3(0, CAM_HEIGHT, 0)
	orbit.rotation.x = -0.16
	add_child(orbit)
	spring = SpringArm3D.new()
	spring.spring_length = CAM_DISTANCE
	spring.margin = 0.18
	spring.collision_mask = 1
	spring.add_excluded_object(get_rid())
	var camera_shape := SphereShape3D.new()
	camera_shape.radius = 0.18
	spring.shape = camera_shape
	_shoulder_probe.shape = camera_shape
	_shoulder_probe.collision_mask = 1
	_shoulder_probe.exclude = [get_rid()]
	orbit.add_child(spring)
	player_camera = Camera3D.new()
	player_camera.name = "SurvivorCamera"
	player_camera.fov = CAM_FOV
	player_camera.near = 0.08
	player_camera.far = 2500  # the map is ~2.3 km long; the Hive should be visible
	spring.add_child(player_camera)
	spring.position.x = CAM_SHOULDER  # the arm overrides its child's transform, so offset the arm itself
	player_camera.current = false
	add_to_group("humans")
	health = HealthScript.new()
	health.name = "Health"
	add_child(health)
	health.configure(CombatData.human("default"))
	health.died.connect(_on_died)
	health.damaged.connect(_flash_damage)
	focus = Focus.new()
	focus.name = "Focus"
	add_child(focus)
	focus.setup(self)
	spawn_point = global_position
	if not start_unarmed:
		equip(STARTING_WEAPON, STARTING_RESERVE)
	else:
		_refresh_gun()


func set_active(enabled: bool) -> void:
	active = enabled
	_tap_cover = false
	_tap_focus = false
	_tap_mark = false
	if not enabled:
		_leave_cover()
		if focus:
			focus.stop()
	_trigger_down = false
	_fire_held_last = false
	_assist = 1.0
	_press_left = 0.0
	_tap_jump = false
	_tap_crouch = false
	if not is_instance_valid(player_camera):
		return
	player_camera.current = enabled
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if enabled else Input.MOUSE_MODE_VISIBLE
	_push_hud()


var _wheel_swap := 0   # 99 next, 98 previous, as in intent.swap

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if use_device_input and not dead and not _building() and not get_tree().paused:
		if event is InputEventJoypadButton and event.button_index==Pad.L1 and event.pressed:
			last_input = "pad"
			_tap_cover = true
		elif event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode==KEY_X or event.keycode==KEY_X) and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
			last_input = "mouse"
			_tap_cover = true
	if use_device_input and not dead and not _building() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if event is InputEventKey and event.pressed and not event.echo:
			_tap_focus = _tap_focus or event.physical_keycode == KEY_Q
			_tap_mark = _tap_mark or event.physical_keycode == KEY_E
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE:
			_tap_mark = true
	# A down/up pair can occur entirely between two physics samples.
	if use_device_input and not dead and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not mantling and not climbing:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not _building() and _reload_left <= PRESS_BUFFER:
			_press_left = PRESS_BUFFER + get_physics_process_delta_time()
		if event is InputEventKey and event.pressed and not event.echo:
			_tap_jump = _tap_jump or event.physical_keycode == KEY_SPACE
			_tap_crouch = _tap_crouch or event.physical_keycode == KEY_C
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		_wheel_swap = 98 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 99
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		last_input = "mouse"
		var sens := MOUSE_SENS * _zoom_scale(ADS_SENS_SCALE)
		orbit.rotation.y -= event.relative.x * sens
		_look_pitch(-event.relative.y * sens * 0.85)
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_press_left = 0.0
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _building() -> bool:
	return build_mode != null and build_mode.enabled


## True on the frame a controller button (or trigger) goes down.
func _pad_edge(key: String, down: bool) -> bool:
	var was: bool = _pad_last.get(key, false)
	_pad_last[key] = down
	return down and not was


func _read_device() -> void:
	var live := active and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var dev := Pad.device() if active else -1
	var combat_ok := not _building()
	var move := Vector2.ZERO
	if live:
		move.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		move.y = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	var stick := Pad.left(dev)
	if stick != Vector2.ZERO:
		move = stick
		last_input = "pad"
	intent.move = move

	# Controller buttons (edges tracked per button).
	var pad_jump := Pad.held(dev, Pad.CROSS)
	var pad_jump_edge := _pad_edge("jump", pad_jump)
	var pad_crouch_edge := _pad_edge("crouch", Pad.held(dev, Pad.CIRCLE))
	var pad_reload_edge := _pad_edge("reload", Pad.held(dev, Pad.SQUARE))
	if _pad_edge("sprint", Pad.held(dev, Pad.L3)):
		_pad_sprint = not _pad_sprint
	if stick.length() < 0.3 or stick.y > -0.5:
		_pad_sprint = false  # letting go of the stick (or turning off forward) ends the toggle

	var jump_key := live and Input.is_physical_key_pressed(KEY_SPACE)
	intent.jump = (jump_key and not _jump_key_last) or pad_jump_edge or (live and _tap_jump)
	_tap_jump = false
	intent.jump_held = jump_key or pad_jump
	_jump_key_last = jump_key
	intent.sprint = (live and Input.is_physical_key_pressed(KEY_SHIFT)) or _pad_sprint
	intent.crouch_hold = live and Input.is_physical_key_pressed(KEY_CTRL)
	var crouch_key := live and Input.is_physical_key_pressed(KEY_C)
	intent.crouch_toggle = (crouch_key and not _crouch_key_last) or pad_crouch_edge or (live and _tap_crouch)
	_tap_crouch = false
	_crouch_key_last = crouch_key
	intent.cover = _tap_cover and combat_ok
	_tap_cover = false
	intent.focus = combat_ok and (_tap_focus or _pad_edge("focus", Pad.held(dev, Pad.R3)))
	_tap_focus = false
	var pad_r1 := _pad_edge("swap", combat_ok and Pad.held(dev, Pad.R1))
	intent.mark = combat_ok and focus.active and (_tap_mark or pad_r1)  # R1 switches guns the rest of the time
	_tap_mark = false
	var mouse_combat := live and combat_ok
	var aim_key := Input.is_physical_key_pressed(KEY_V)  # for trackpads without a right click
	intent.aim = (mouse_combat and (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or aim_key)) or (combat_ok and Pad.trigger(dev, Pad.L2)) or (live and _force_aim)
	# Hysteresis keeps a trigger hovering near the threshold from double tapping.
	var trigger_level := Input.get_joy_axis(dev, Pad.R2) if dev >= 0 else 0.0
	_trigger_down = combat_ok and trigger_level > (Pad.TRIGGER_DOWN * .56 if _trigger_down else Pad.TRIGGER_DOWN)
	intent.fire = (mouse_combat and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) or _trigger_down
	var reload_key := mouse_combat and Input.is_physical_key_pressed(KEY_R)
	intent.reload = (reload_key and not _reload_key_last) or (combat_ok and pad_reload_edge)
	_reload_key_last = reload_key
	if intent.reload and load_emplacement.is_valid() and load_emplacement.call(): intent.reload=false
	# Switching guns: 0 / 9, 1-3, the mouse wheel, R1, or D-pad left / right.
	var pick := -1
	if mouse_combat:
		for i in range(FAVORITE_SLOTS):
			if _pad_edge("key%d" % i, Input.is_physical_key_pressed(KEY_1 + i)):
				pick = i
		if _wheel_swap > 0:
			pick = _wheel_swap
	_wheel_swap = 0
	if _pad_edge("key_next", mouse_combat and Input.is_physical_key_pressed(KEY_0)):
		pick = 99
	if _pad_edge("key_prev", mouse_combat and Input.is_physical_key_pressed(KEY_9)):
		pick = 98
	if (pad_r1 and not focus.active) or _pad_edge("swap_right", combat_ok and Pad.held(dev, Pad.DPAD_RIGHT)):
		pick = 99
	if _pad_edge("swap_left", combat_ok and Pad.held(dev, Pad.DPAD_LEFT)):
		pick = 98
	intent.swap = pick


# Scale angular motion with the live focal length, including transitions.
func _zoom_scale(full_scale: float) -> float:
	var ratio := tan(deg_to_rad(player_camera.fov)*.5) / tan(deg_to_rad(CAM_FOV)*.5)
	return minf(1.,ratio) * lerpf(1.,full_scale,smoothstep(0.,CAM_FOV-ADS_FOV,CAM_FOV-player_camera.fov))

func _look_pitch(amount: float) -> void:
	# Pulling back through a kick cancels its remaining automatic return.
	_recoil = maxf(0.,_recoil+minf(0.,amount))
	orbit.rotation.x = clampf(orbit.rotation.x+amount,-1.2,.55)

func _process(delta: float) -> void:
	if active and use_device_input and not dead and not mantling:
		_pad_look(delta / maxf(Engine.time_scale, 0.01), Pad.right(Pad.device()))  # aiming stays full speed in slow motion


## Right-stick look. Public so tests can feed a stick value directly.
func _pad_look(delta: float, look: Vector2) -> void:
	if look == Vector2.ZERO:
		_pad_full_tilt = 0.0
		return
	last_input = "pad"
	var strength := pow(look.length(), PAD_CURVE)
	var dir := look.normalized()
	if look.length() > 0.95 and not aiming:
		_pad_full_tilt += delta
	else:
		_pad_full_tilt = 0.0
	var boost := 1.0 + (PAD_BOOST - 1.0) * clampf((_pad_full_tilt - PAD_BOOST_DELAY) / PAD_BOOST_RAMP, 0.0, 1.0)
	var friction := lerpf(_assist,1.,smoothstep(.64,.97,look.length()))
	var scale := strength * boost * _zoom_scale(PAD_ADS_SCALE) * friction
	orbit.rotation.y -= dir.x * PAD_YAW_SPEED * scale * delta
	_look_pitch(-dir.y * PAD_PITCH_SPEED * scale * delta)


## 1.0 normally; slower while a controller player's crosshair sits on a live alien.
func aim_assist_scale() -> float:
	if last_input != "pad" or _building() or not is_instance_valid(player_camera) or not player_camera.is_inside_tree():
		return 1.0
	var cam := player_camera.get_camera_transform()
	var forward := -cam.basis.z
	var best := 1.
	for alien in get_tree().get_nodes_in_group("aliens"):
		if not alien.has_method("aim_point") or not alien.is_alive():
			continue
		var centre: Vector3 = alien.aim_point()
		var to := centre - cam.origin
		var along := to.dot(forward)
		if along > ASSIST_RANGE or along < .5:
			continue
		# A rounded torso region, with a gradual edge and no automatic rotation.
		var nearest := Geometry3D.get_closest_point_to_segment(cam.origin+forward*along,
			centre-Vector3.UP*.30, centre+Vector3.UP*.48)
		var distance := (cam.origin+forward*along).distance_to(nearest)
		var radius := clampf(.38+along*.015,.43,ASSIST_RADIUS)
		if distance >= radius:
			continue
		var factor := lerpf(ASSIST_SLOWDOWN,1.,smoothstep(.11,radius,distance))
		if factor >= best:
			continue
		var query := PhysicsRayQueryParameters3D.create(cam.origin,nearest,1 | 4,[get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty() or hit.collider == alien:
			best = factor
	return best


# ---------------------------------------------------------------- health

## Body point used as an aim target by enemies.
func aim_point() -> Vector3:
	return global_position + Vector3.UP * (0.8 if crouching else 1.2 * RIDER_SCALE)

func head_point() -> Vector3:
	return global_position + Vector3.UP * (capsule.height-.15 if crouching else 1.68 * RIDER_SCALE)

func is_alive() -> bool:
	return not dead

func _flash_damage(_amount: float, info: Dictionary) -> void:
	if not active or not hud or not hud.has_method("damage_flash"):
		return
	var src = info.get("source")
	var bearing := Vector2.ZERO
	if is_instance_valid(src) and src is Node3D and player_camera:
		var incoming := (src as Node3D).global_position-global_position
		var local := player_camera.global_basis.inverse()*incoming
		bearing = Vector2(local.x,local.z).normalized()
		_hurt_side = bearing.x if absf(bearing.x)>.24 else (.37 if bearing.x>=0. else -.37)
		_hurt_left = .34
	var rect := hud.get("damage_vignette") as ColorRect
	if rect:
		if not _damage_edges:
			_damage_edges = ShaderMaterial.new()
			_damage_edges.shader = preload("res://assets/fx/rider_damage.gdshader")
		if rect.material==null or rect.material==_damage_edges:
			rect.material = _damage_edges
			_damage_edges.set_shader_parameter("direction",bearing)
	hud.damage_flash()

func founder_skill(i:int)->bool:
	var game=get_parent()
	return game!=null and game.get("campaign")!=null and game.campaign.town!=null and game.campaign.town.learned(i)

func take_damage(amount: float, point: Vector3 = Vector3.ZERO, _normal: Vector3 = Vector3.ZERO, info: Dictionary = {}) -> void:
	if dead:
		return
	if not info.has("head") and point != Vector3.ZERO:
		info["head"] = point.y - global_position.y >= (CROUCH_HEAD if crouching else STAND_HEAD)
	if get_parent().get("campaign"):
		amount*=1.-.08*get_parent().campaign.community.rank("Strength")
	if health.health<25 and founder_skill(8):amount*=.6
	health.apply(amount, info)
	_push_hud()
	if amount > 0.0 and String(info.get("kind", "")) != "need":
		add_shake(clampf(0.3 + amount / 40.0, 0.3, 0.8))
		if active:
			Sfx.play(self, "hurt", global_position + Vector3.UP, -4.0, 0.1, 30.0)
		var source = info.get("source")
		if active and hud and hud.has_method("damage_from") and source is Node3D and is_instance_valid(source) and player_camera:
			# Angle of the attacker around the screen: 0 = straight ahead, + = to the right.
			var local := player_camera.global_transform.basis.inverse() * ((source as Node3D).global_position - global_position)
			hud.damage_from(atan2(local.x, -local.z))

func _on_died(_info: Dictionary) -> void:
	dead = true
	focus.stop()
	_leave_cover()
	_tap_cover = false
	_press_left = 0.0
	sprinting = false
	sliding = false
	aiming = false
	mantling = false
	_reload_left = 0.0
	remove_from_group("humans")
	if rig:
		var from = _info.get("source")
		var push := visual.global_basis.z
		if from is Node3D and is_instance_valid(from):
			push = global_position - (from as Node3D).global_position
			push.y = 0.0
		_knock = Knockout.start(self, rig, push.normalized(), velocity, 1000.0)
	else:
		_death_tween = create_tween()
		_death_tween.tween_property(visual, "rotation:x", -PI / 2, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_death_tween.parallel().tween_property(visual, "position:y", 0.25, 0.45)
	if active:
		Sfx.play(self, "oof", global_position + Vector3.UP, 0.0, 0.05, 30.0)
	if hud and hud.has_method("show_death"):
		hud.show_death(true)
	died_signal.emit()

## Puts on one of the playable bodies (BODIES). The placeholder is available for debugging.
var role_art:=""
func take_role(art: String) -> void:
	if art==role_art: return
	role_art=art
	set_body(0)

func set_body(index: int) -> bool:
	if BODIES.is_empty():
		return false
	index = posmod(index, BODIES.size())
	var path: String = BODIES[index]["path"] if role_art=="" else preload("res://scripts/town/town_art.gd").CAST+role_art+".scn"
	if not ResourceLoader.exists(path):
		push_warning("Body model missing: %s" % path)
		return false
	if body_model:
		body_model.queue_free()
		rig.queue_free()
	if body_pivot == null:
		body_pivot = _pivot(visual, "BodyModel", Vector3.ZERO)
	body_model = (load(path) as PackedScene).instantiate()
	body_pivot.add_child(body_model)
	body_model.rotation.y = PI
	body_model.scale = Vector3.ONE * RIDER_SCALE
	for child in visual.get_children():
		child.visible = child == body_pivot
	rig = preload("res://scripts/anim/frontier_rig.gd").new()
	body_pivot.add_child(rig)
	rig.setup(body_model)
	_refresh_gun()
	body_index = index
	return true

func body_name() -> String:
	return BODIES[body_index]["name"] if body_index >= 0 else "Survivor"

func respawn() -> void:
	_leave_cover()
	if _death_tween and _death_tween.is_valid():
		_death_tween.kill()
	if is_instance_valid(_knock):
		_knock.queue_free()
		_knock = null
		if rig.has_method("get_up"):
			rig.get_up()
		if rig.gun:
			rig.gun.visible = true
	_look_pitch(-_recoil)
	_shake = 0.
	_hurt_left = 0.
	_stride_roll = 0.
	_buffer = 0.
	crouch_toggled = false
	_fire_held_last = false
	_since_shot = 10.
	dead = false
	if rig: rig.stand_up()
	health.configure(CombatData.human("default"))
	add_to_group("humans")
	global_position = spawn_point
	velocity = Vector3.ZERO
	visual.rotation.x = 0.0
	visual.position.y = 0.0
	stamina = STAMINA_MAX
	if crouching:
		_set_crouched(false)
	if hud and hud.has_method("show_death"):
		hud.show_death(false)
	_push_hud()

# ---------------------------------------------------------------- movement

func _physics_process(delta: float) -> void:
	if dead:
		if active and use_device_input and (Input.is_physical_key_pressed(KEY_ENTER) or Pad.held(Pad.device(), Pad.OPTIONS)):
			if on_wake.is_valid():
				on_wake.call()
			else:
				respawn()
			return
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		velocity.x = move_toward(velocity.x, 0.0, GROUND_DECEL * delta)
		velocity.z = move_toward(velocity.z, 0.0, GROUND_DECEL * delta)
		move_and_slide()
		if rig and not is_instance_valid(_knock): rig.update({}, delta)
		return
	if use_device_input:
		_read_device()
	focus.tick(delta)
	_weapon_timers(delta)
	if mantling:
		_update_mantle(delta)
		_update_camera(delta)
		_animate(delta)
		return
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		last_landing_speed = _fall_speed
		_land_impact = clampf((_fall_speed - 3.0) / 11.0, 0.0, 1.0)
		if _fall_speed > 2.5 and active:
			Sfx.play(self, "land", global_position, -8.0 + 8.0 * _land_impact)
			add_shake(0.15 + 0.45 * _land_impact)
		var fall := CombatData.fall()
		var excess := last_landing_speed - float(fall.safe_speed)
		if excess > 0.0:
			take_damage(excess * float(fall.per_mps), Vector3.ZERO, Vector3.ZERO, {"kind": "fall", "head": false})
			if dead:
				return
		_fall_speed = 0.0
	_was_on_floor = on_floor
	if not rig:
		_footsteps(on_floor, delta)
	_coyote = COYOTE_TIME if on_floor else _coyote - delta
	_buffer = JUMP_BUFFER if intent.jump and not mounted else _buffer - delta
	_slide_cooldown -= delta
	var move: Vector2 = intent.move
	if move.length() > 1.0:
		move = move.normalized()
	var horizontal := Vector2(velocity.x, velocity.z)

	if mounted: intent.cover = false
	_update_cover(move,delta)
	if cover or mounted:
		move = Vector2.ZERO
	# Crouch and slide.
	if intent.crouch_toggle:
		crouch_toggled = not crouch_toggled
	var want_crouch: bool = (not peeking) if cover else (intent.crouch_hold or crouch_toggled)
	if sliding:
		_slide_age += delta
		var brake: bool = move.y > .55 or (_slide_age>.12 and intent.crouch_toggle)
		if brake or (intent.aim and not _building()):
			sliding = false
			_slide_cooldown = SLIDE_COOLDOWN
	if want_crouch and not crouching:
		if not cover and on_floor and sprinting and not intent.aim and horizontal.length() >= SLIDE_MIN_SPEED and _slide_cooldown <= 0.0:
			_start_slide()
		_set_crouched(true, CoverSpot.LOW if cover else CROUCH_HEIGHT)
	elif cover and want_crouch and capsule.height > CoverSpot.LOW+.01:
		_set_crouched(true, CoverSpot.LOW)
	elif not want_crouch and crouching and not sliding and _can_stand():
		_set_crouched(false)

	aiming = (peeking if cover else bool(intent.aim)) and not sliding and not _building() and not climbing

	# Sprint and stamina.
	var forward := move.y < -0.5
	if stamina_locked and stamina >= STAMINA_RESUME:
		stamina_locked = false
	sprinting = intent.sprint and not burdened and forward and not aiming and not crouching and not stamina_locked \
		and _since_shot > 0.3 and stamina > 0.0
	if sprinting and horizontal.length() > 1.0:
		stamina = maxf(stamina - STAMINA_DRAIN * delta * (1.65 if tired else 1.), 0.0)
		_regen_wait = STAMINA_REGEN_DELAY
		if stamina <= 0.0:
			stamina_locked = true
			sprinting = false
	else:
		_regen_wait -= delta
		if _regen_wait <= 0.0:
			stamina = minf(stamina + STAMINA_REGEN * (TIRED_REGEN if tired else 1.0) * delta, STAMINA_MAX)

	# Ladders (guard towers): push into one to climb, back off it to climb down.
	var ladder := _ladder_here()
	if not cover and (ladder or climbing) and _climb(ladder, move):
		_update_camera(delta)
		_handle_weapon()
		_animate(delta)
		_push_hud()
		return

	# Horizontal motion.
	var dir := Vector3(move.x, 0, move.y).rotated(Vector3.UP, orbit.rotation.y)
	if sliding:
		_slide(delta, on_floor, dir)
	else:
		var speed := JOG_SPEED
		if sprinting:
			speed = SPRINT_SPEED
		if aiming:
			speed = WALK_SPEED
		if crouching:
			speed = CROUCH_SPEED*(1.3 if founder_skill(15) else 1.)
		if move.y > 0.1:
			speed *= BACKPEDAL_SCALE
		if riding: speed = (15. if sprinting else 12.)*(1.1 if get_meta("fast_mount",false) else 1.)
		speed *= _wade_factor()
		if global_position.z < -219.: speed *= preload("res://scripts/world/north_road.gd").pace(Vector2(global_position.x,global_position.z))
		var target := Vector2(dir.x, dir.z) * speed
		if on_floor:
			var rate := GROUND_ACCEL if target.length() > 0.01 else GROUND_DECEL
			if horizontal.dot(target) < 0.0:
				rate *= 1.45  # plant the outside foot and cut back
			elif aiming and horizontal.length() > speed:
				rate = GROUND_DECEL
			horizontal = horizontal.move_toward(target, rate * delta)
		elif target.length() > 0.01:
			# Steer in the air without losing momentum you already have.
			var limit := maxf(horizontal.length(), speed)
			var alignment := maxf(0.,horizontal.normalized().dot(target.normalized()))
			if not aiming:
				# A slide jump carries its launch speed while the stick points forward.
				target = target.normalized()*maxf(target.length(),horizontal.length()*alignment)
			horizontal = horizontal.move_toward(target, AIR_ACCEL * delta).limit_length(limit)
		velocity.x = horizontal.x
		velocity.z = horizontal.y

	if cover:
		var snap := cover.motion(global_position,peeking,9.5 if _cover_slide>0 else 5.8)
		velocity.x = snap.x
		velocity.z = snap.z
	# Gravity, jump, mantle.
	if not on_floor:
		velocity.y -= GRAVITY * (FALL_GRAVITY_SCALE if velocity.y < 0.0 else 1.0) * delta
		velocity.y = maxf(velocity.y, -TERMINAL_FALL)
		_fall_speed = -velocity.y
	if _buffer > 0.0 and _coyote > 0.0:
		if crouching and not _can_stand():
			pass
		else:
			velocity.y = JUMP_VELOCITY
			_buffer = 0.0
			_coyote = 0.0
			if sliding:
				_slide_cooldown = SLIDE_COOLDOWN
			sliding = false
			crouch_toggled = false
			if crouching:
				_set_crouched(false)
	elif not on_floor and intent.jump_held and move.y < -0.3 and not crouching:
		if _try_mantle(dir if dir.length() > 0.1 else _aim_forward()):
			_update_camera(delta)
			_animate(delta)
			return

	if not sliding and not cover:
		var lift := StepUp.try(self, get_physics_process_delta_time(), STEP_HEIGHT)
		if lift > 0.0:
			# Ease the camera and body up the step instead of popping.
			orbit.position.y -= lift
			_step_visual -= lift
	move_and_slide()
	_face(dir, delta)
	_update_camera(delta)
	_handle_weapon()
	_animate(delta)
	if _step_visual < 0.0:
		_step_visual = minf(_step_visual + delta * 3.0, 0.0)
		visual.position.y += _step_visual
	_push_hud()


# ---------------------------------------------------------------- cover

func _leave_cover() -> void:
	if cover and crouching:
		_set_crouched(true, CROUCH_HEIGHT)
	cover = null
	_cover_slide = 0.
	_cover_sprint_latch = false
	peeking = false
	_cover_press = false
	_cover_stall = 0.

func _cover_hint(message: String) -> void:
	if active and hud and hud.has_method("toast"):
		hud.toast(message)

func _enter_cover() -> void:
	var space := get_world_3d().direct_space_state
	var start := global_position + Vector3.UP*.88
	var forward := _aim_forward()
	var rush := sprinting and not riding and is_on_floor() and Vector2(velocity.x,velocity.z).length()>=SLIDE_MIN_SPEED
	for angle in [0.,.52,-.52,1.05,-1.05,1.57,-1.57]:
		var hit := CoverSpot.ray(space,start,start+forward.rotated(Vector3.UP,angle)*(3.4 if rush and absf(angle)<.6 else 1.85))
		var spot := CoverSpot.new()
		if not spot.configure(space,hit,global_position.y):
			continue
		cover = spot
		if rush:
			_cover_slide = clampf(spot.distance_to(global_position,false)/8.5+.12,.23,.48)
			_cover_sprint_latch = true
		crouch_toggled = false
		sprinting = false
		_pad_sprint = false
		_buffer = 0.
		if cover.blocked:
			_cover_hint("Move along the wall to a corner")
		else:
			_cover_hint("L2 to peek   ·   L1 to leave" if last_input=="pad" else "Aim to peek   ·   X to leave")
		return
	_cover_hint("Move closer to cover")

func _update_cover(move: Vector2, dt: float) -> void:
	var toggle: bool = intent.get("cover",false)
	intent.cover = false
	if _building() or intent.jump or climbing or sliding or not is_on_floor():
		_leave_cover()
		return
	if cover == null:
		if toggle:
			_enter_cover()
		if not cover:
			return
	elif toggle or intent.crouch_toggle or move.y>.65 or (intent.sprint and move.y<-.5 and not _cover_sprint_latch):
		_leave_cover()
		return
	var space := get_world_3d().direct_space_state
	if not intent.sprint or move.y>-.5:_cover_sprint_latch=false
	_cover_slide=maxf(0.,_cover_slide-dt)
	if not cover.intact(space) or absf(cover.anchor.y-global_position.y)>.65 or cover.distance_to(global_position,false)>(3.5 if _cover_slide>0 else 3.):
		_leave_cover()
		return
	# Stay on a continuous face while shuffling, including across panel seams.
	if (not intent.aim or cover.blocked) and absf(move.x)>.12 and cover.distance_to(global_position,false)<.23:
		var next := cover.anchor + cover.tangent()*move.x*2.45*dt
		var a := next+Vector3.UP*.88
		var candidate := CoverSpot.new()
		if candidate.configure(space,CoverSpot.ray(space,a,a-cover.normal*1.05),next.y) and candidate.normal.dot(cover.normal)>.92:
			cover = candidate
	peeking = _cover_slide<=.0 and intent.aim and not cover.blocked and not reloading()
	if not peeking:
		_cover_press = false
	# A moving anchor leads the shuffling body by about 19 cm.
	if cover.distance_to(global_position,peeking)>.31:
		_cover_stall += dt
		if _cover_stall>1.:
			_leave_cover()
	else:
		_cover_stall = 0.

func _cover_ready() -> bool:
	return peeking and not crouching and crouch_amount<.28 and cover.distance_to(global_position,true)<.12

# ---------------------------------------------------------------- ladders and water

const CLIMB_SPEED := 2.4
const LADDER_GAP := 0.32     # how far from the rungs you hang
var climbing := false
var _terrain: Node = null
var _terrain_looked := false

var _rungs := {}              # what the hands and feet need to find the rungs
var _ledge := Vector3.INF     # where both palms go when he vaults

func _ladder_here() -> Node3D:
	for node in get_tree().get_nodes_in_group("ladders"):
		var l := node as Node3D
		if l == null or not l.is_visible_in_tree():
			continue
		var local := l.global_transform.affine_inverse() * global_position
		if absf(local.x) < 0.6 and local.z > -0.15 and local.z < 0.9 and local.y > -0.4 and local.y < float(l.get_meta("top", 3.0)) + 0.3:
			return l
	return null

## Moves you on a ladder this frame. Returns false when you're not on it.
func _climb(ladder: Node3D, move: Vector2) -> bool:
	if ladder == null or _building() or sliding or dead:
		climbing = false
		return false
	var into := -ladder.global_transform.basis.z
	into.y = 0.0
	into = into.normalized()
	var wish := Vector3(move.x, 0, move.y).rotated(Vector3.UP, orbit.rotation.y)
	var push := wish.dot(into)   # + = toward the tower
	var local := ladder.global_transform.affine_inverse() * global_position
	var top := float(ladder.get_meta("top", 3.0))
	if not climbing:
		var start_up := push > 0.5
		var start_down := not is_on_floor() and local.y > 0.6 and push < -0.3
		if not (start_up or start_down):
			return false
		climbing = true
	if intent.jump:
		climbing = false
		velocity = -into * 3.0 + Vector3.UP * 3.0
		return false
	if local.y >= top - 0.06 and push > 0.3:
		# Over the top and onto the deck.
		climbing = false
		velocity = into * 3.2 + Vector3.UP * 2.6
		move_and_slide()
		return true
	var climb := 0.0
	if push > 0.3:
		climb = CLIMB_SPEED
	elif push < -0.3:
		climb = -CLIMB_SPEED
	if climb < 0.0 and is_on_floor():
		climbing = false
		return false
	# Hang LADDER_GAP out from the rungs, centred on them.
	var side := ladder.global_transform.basis.x
	velocity = Vector3(0, climb, 0) + into * clampf((local.z - LADDER_GAP) * 5.0, -1.5, 1.5) - side * clampf(local.x * 5.0, -1.5, 1.5)
	_fall_speed = 0.0
	sprinting = false
	move_and_slide()
	local = ladder.to_local(global_position)
	_rungs = {"feet": local.y, "gap": local.z, "first": float(ladder.get_meta("rung_first", 0.35)), "step": float(ladder.get_meta("rung_step", 0.4)), "count": int(ladder.get_meta("rungs", 8))}
	visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-into.x, -into.z), 0.3)
	return true

## Slower in the creek (anything over shin deep).
var riding:=false

func _wade_factor() -> float:
	if not _terrain_looked:
		_terrain_looked = true
		_terrain = get_tree().get_first_node_in_group("ranch_terrain")
	if _terrain == null or not is_on_floor():
		return 1.0
	return RanchLayout.WADE_SPEED if _terrain.wading_at(global_position) else 1.0

func _set_crouched(on: bool, low_height := CROUCH_HEIGHT) -> void:
	crouching = on
	if not on:
		sliding = false
	capsule.height = low_height if on else STAND_HEIGHT
	collider.position.y = capsule.height * 0.5


func _can_stand() -> bool:
	var probe := CapsuleShape3D.new()
	probe.radius = CAPSULE_RADIUS - 0.02
	probe.height = STAND_HEIGHT - 0.05
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = probe
	params.transform = Transform3D(Basis(), global_position + Vector3.UP * (STAND_HEIGHT * 0.5 + 0.03))
	params.collision_mask = collision_mask
	params.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(params, 1).is_empty()


func _start_slide() -> void:
	_slide_age = 0.0
	sliding = true
	sprinting = false
	var h := Vector2(velocity.x, velocity.z)
	var d := h.normalized()
	var s := maxf(h.length(), SLIDE_BOOST)
	velocity.x = d.x * s
	velocity.z = d.y * s


func _slide(delta: float, on_floor: bool, steer: Vector3) -> void:
	var h := Vector3(velocity.x, 0, velocity.z)
	var speed := h.length()
	var d := h / speed if speed > 0.01 else -global_transform.basis.z
	if on_floor:
		var n := get_floor_normal()
		var downhill := Vector3(n.x, 0, n.z)  # floor normal leans toward the downhill side
		speed += SLIDE_SLOPE_ACCEL * d.dot(downhill) * delta
		speed -= SLIDE_FRICTION * delta
	if steer.length() > 0.1:
		var angle := d.signed_angle_to(steer.normalized(),Vector3.UP)
		d = d.rotated(Vector3.UP,clampf(angle,-SLIDE_STEER*delta,SLIDE_STEER*delta))
	speed = minf(speed, SLIDE_MAX_SPEED)
	velocity.x = d.x * speed
	velocity.z = d.z * speed
	if speed < SLIDE_END_SPEED:
		sliding = false
		_slide_cooldown = SLIDE_COOLDOWN


func _aim_forward() -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.UP, orbit.rotation.y)


func _try_mantle(forward: Vector3) -> bool:
	forward = Vector3(forward.x, 0, forward.z).normalized()
	if forward.length() < 0.5:
		return false
	var space := get_world_3d().direct_space_state
	var feet := global_position
	var wall := {}
	for height in [0.6, 1.1, 1.6]:
		var q := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * height, feet + Vector3.UP * height + forward * MANTLE_REACH, collision_mask, [get_rid()])
		wall = space.intersect_ray(q)
		if not wall.is_empty():
			break
	if wall.is_empty():
		return false
	var above: Vector3 = Vector3(wall.position.x, feet.y, wall.position.z) + forward * 0.4
	var down := PhysicsRayQueryParameters3D.create(above + Vector3.UP * (MANTLE_MAX + 0.4), above + Vector3.UP * (MANTLE_MIN - 0.1), collision_mask, [get_rid()])
	var top := space.intersect_ray(down)
	if top.is_empty() or top.normal.y < 0.7:
		return false
	var rise: float = top.position.y - feet.y
	if rise < MANTLE_MIN or rise > MANTLE_MAX:
		return false
	var room := CapsuleShape3D.new()
	room.radius = CAPSULE_RADIUS - 0.02
	room.height = STAND_HEIGHT - 0.1
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = room
	params.transform = Transform3D(Basis(), top.position + Vector3.UP * (STAND_HEIGHT * 0.5 + 0.06))
	params.collision_mask = collision_mask
	params.exclude = [get_rid()]
	if not space.intersect_shape(params, 1).is_empty():
		return false
	mantling = true
	_mantle_from = feet
	_ledge = Vector3(wall.position.x, top.position.y, wall.position.z)
	_mantle_to = top.position + Vector3.UP * 0.03
	_mantle_t = 0.0
	velocity = Vector3.ZERO
	sprinting = false
	return true


func _update_mantle(delta: float) -> void:
	_mantle_t = minf(_mantle_t + delta / MANTLE_TIME, 1.0)
	var up := smoothstep(0.0, 0.65, _mantle_t)
	var over := smoothstep(0.35, 1.0, _mantle_t)
	var p := _mantle_from.lerp(_mantle_to, over)
	p.y = lerpf(_mantle_from.y, _mantle_to.y, up)
	global_position = p
	if _mantle_t >= 1.0:
		mantling = false
		_was_on_floor = true


func _face(dir: Vector3, delta: float) -> void:
	var yaw := visual.rotation.y
	var strafe := not _building() and not sprinting and not sliding and (not weapon.is_empty() or aiming)
	if cover and not peeking:
		yaw = atan2(cover.normal.x,cover.normal.z) + (-1.48 if cover.side >= 0 else 1.48)
	elif strafe or (sliding and not weapon.is_empty() and (_since_shot<.5 or intent.fire)):
		yaw = orbit.rotation.y  # weapon out: face the crosshair and strafe
	elif sliding:
		# Lean into the actual slide arc while steering, even when the stick snaps sideways.
		yaw = atan2(-velocity.x, -velocity.z)
	elif dir.length_squared() > 0.01:
		yaw = atan2(-dir.x, -dir.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, yaw, 1.0 - exp((-14. if cover and not peeking else (-26.0 if strafe else -16.0)) * delta))


func _update_camera(delta: float) -> void:
	var k := 1.0 - exp((-27.0 if aiming else -19.0) * delta)
	# Move along the sightline so zoom never displaces the centre of the shot.
	var armed := not weapon.is_empty() and not _building()
	var tucked := cover != null and not peeking
	var follow := 1. - smoothstep(.32,.87,_since_shot) if armed else 0.
	var length := CAM_DISTANCE
	if aiming:
		length = ADS_DISTANCE
	elif tucked:
		length = 1.58
	elif armed and not sprinting and not sliding:
		length -= .29+.31*follow
	spring.spring_length = lerpf(spring.spring_length, length+(1.5 if riding else 0.), k if aiming else 1.-exp(-12.*delta))
	# The spring arm only protects the longitudinal axis. Sweep the lateral
	# shoulder too so the camera cannot swing through the side of a doorway.
	var offset := ADS_SHOULDER if aiming else CAM_SHOULDER
	if tucked:
		offset = .42
	if cover and cover.side < 0:
		offset = -offset
	_shoulder_probe.transform = Transform3D(Basis.IDENTITY,orbit.global_position)
	_shoulder_probe.motion = orbit.global_basis.x*offset
	var safe := get_world_3d().direct_space_state.cast_motion(_shoulder_probe)[0] * offset
	var shoulder := lerpf(spring.position.x,offset,1.-exp(-11.*delta))
	spring.position.x = clampf(shoulder,-absf(safe),absf(safe))
	if first_person:
		spring.position.x=0.
		spring.spring_length=0.
	if first_person or _first_gun: _first_person_weapon()
	var fov := CAM_FOV
	if aiming:
		fov = RIFLE_ADS_FOV if WeaponModels.kind_of(String(weapon.get("id", ""))) == "rifle" else ADS_FOV
	elif tucked:
		fov = 57.
	elif sprinting and Vector2(velocity.x, velocity.z).length() > 1.0:
		fov = SPRINT_FOV
	elif armed and not sliding:
		fov = 67.-4.*follow
	player_camera.fov = lerpf(player_camera.fov, fov, k if aiming or player_camera.fov < CAM_FOV else 1.0 - exp(-8.0 * delta))
	var eye := CAM_HEIGHT - (.76 if sliding else (.62 if crouching else 0.))
	if cover:
		eye = CAM_HEIGHT if peeking else 1.35
	if riding: eye+=.88
	orbit.position.y = lerpf(orbit.position.y, eye-.061*_land_impact,1.-exp(-16.*delta))
	if last_input=="pad" and active and use_device_input:
		_assist=lerpf(_assist,aim_assist_scale(),1.-exp(-37.*delta))
	else:
		_assist=1.
	# Recoil kicks the view up and settles back.
	var recover := 0.
	if _since_shot>.048:
		recover = minf(_recoil, _recoil*(1.-exp(-RECOIL_RECOVER*1.58*delta))+.012*delta)
	_recoil -= recover
	orbit.rotation.x = maxf(-1.2, orbit.rotation.x - recover)
	_shake = maxf(_shake - delta * 2.2, 0.0)
	var amount := _shake * _shake * (.56 if aiming else 1.)
	# A small roll follows foot contacts and shoulder impacts. Roll leaves
	# the centre ray unchanged. Fade it out before the sights settle.
	_hurt_left = maxf(0.,_hurt_left-delta)
	var travel_roll := 0.
	if rig and is_on_floor() and not aiming and not cover and not sliding and not mantling and not climbing:
		travel_roll = (.0038+.004*rig.run)*sin(TAU*(rig.cycle-.12))*rig.stride
	_stride_roll = lerpf(_stride_roll,travel_roll,1.-exp(-17.*delta))
	var t := idle_time
	player_camera.h_offset = amount * 0.09 * sin(t * 47.0 + 1.3) * cos(t * 23.0)
	player_camera.v_offset = amount * 0.07 * sin(t * 53.0) * cos(t * 31.0 + 0.7)
	player_camera.rotation.z = _stride_roll + amount*.022*sin(t*37.+2.1) + _hurt_side*.032*_hurt_pose()

func _hurt_pose() -> float:
	return smoothstep(0.,.3,_hurt_left)*(1.-smoothstep(.29,.34,_hurt_left))


## Adds camera shake (0..1). Shots are about 0.2, a hard hit 0.5+.
func add_shake(amount: float) -> void:
	_shake = clampf(maxf(_shake, amount), 0.0, 1.0)


## Footstep sounds, spaced to match his stride (longer steps when running).
func _footsteps(on_floor: bool, delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	if not on_floor or sliding or mantling or speed < 0.6:
		_step_dist = minf(_step_dist, 0.3)
		return
	_step_dist += speed * delta
	var stride := lerpf(0.76, 1.3, clampf((speed - 1.5) / 2.7, 0.0, 1.0))
	if _step_dist >= stride:
		_step_dist -= stride
		var vol := -16.0 if crouching else (-9.0 if speed > 5.0 else -12.0)
		Sfx.play(self, "step", global_position, vol, 0.12, 40.0)


# ---------------------------------------------------------------- weapon

## Takes a gun in hand (adding it if you don't carry it) with `spare` rounds for it.
func equip(id: String, spare: int = 0) -> void:
	if not give_weapon(id, false):
		return
	for i in range(weapons.size()):
		if weapons[i].id == id:
			switch_to(i)
	reserve = spare
	_push_hud()

## Stats for a weapon id from the spreadsheet's Weapons tab.
static func weapon_stats(id: String) -> Dictionary:
	var row := Content.weapon(id)
	if row.is_empty():
		return {}
	var r := func(key: String) -> int: return clampi(int(row.get(key, 1) if row.get(key) != null else 1), 1, 5)
	var size := int(row.get("magazine", 6)) if row.get("magazine") != null else 6
	var reload := 1.8
	if size > 10:
		reload = 2.6
	elif WeaponModels.kind_of(id) == "rifle":
		reload = 2.4
	return {"id": id, "name": row["name"], "ammo": String(row.get("ammo", "")),
		"damage": DAMAGE_BY_RATING[r.call("damage")] * (.75 if id=="hunting_rifle" else 1.), "rate": RATE_BY_RATING[r.call("fire_rate")],
		"range": REVOLVER_RANGE if id == "38_revolver" else RANGE_BY_RATING[r.call("range")] * (.75 if id=="hunting_rifle" else 1.), "magazine": size, "reload": reload}

## Picks up a gun (loaded). With `draw`, puts it in your hands if they're empty.
func give_weapon(id: String, draw := true) -> bool:
	var stats := weapon_stats(id)
	if stats.is_empty():
		push_warning("Unknown weapon %s" % id)
		return false
	for w in weapons:
		if w.id == id:
			return true
	weapons.append({"id": id, "mag": int(stats.magazine)})
	if favorites.has("") and not favorites.has(id):
		favorites[favorites.find("")] = id
	if draw and slot < 0:
		switch_to(weapons.size() - 1)
	_push_hud()
	return true

func add_ammo(caliber: String, rounds: int) -> void:
	ammo[caliber] = int(ammo.get(caliber, 0)) + rounds
	_push_hud()

func has_weapon(id: String) -> bool:
	return weapons.any(func(w): return w.id == id)

## Puts gun `i` in your hands (keeps the other's magazine as it was).
func switch_to(i: int) -> void:
	if i < 0 or i >= weapons.size() or i == slot:
		return
	if slot >= 0 and slot < weapons.size():
		weapons[slot].mag = mag
	slot = i
	_press_left = 0.0
	weapon = weapon_stats(String(weapons[i].id))
	mag = int(weapons[i].mag)
	_reload_left = 0.0
	_draw_left = DRAW_TIME
	_fire_cooldown = maxf(_fire_cooldown,DRAW_TIME)
	_refresh_gun()
	if active and hud and hud.has_method("toast"):
		hud.toast(String(weapon.name))
	_push_hud()

## What you carry, for saves.
func kit_state() -> Dictionary:
	if slot >= 0 and slot < weapons.size():
		weapons[slot].mag = mag
	return {"weapons": weapons.duplicate(true), "ammo": ammo.duplicate(), "slot": slot, "favorites": favorites.duplicate()}

func load_kit(state: Dictionary) -> void:
	weapons.clear()
	for w in state.get("weapons", []):
		if w is Dictionary and not weapon_stats(String(w.get("id", ""))).is_empty():
			weapons.append({"id": String(w.id), "mag": int(w.get("mag", 0))})
	favorites = ["", "", ""]
	var saved_favorites = state.get("favorites", null)
	if not saved_favorites is Array:  # older saves: the first guns carried
		saved_favorites = weapons.map(func(w): return w.id)
	for i in mini(saved_favorites.size(), FAVORITE_SLOTS):
		if has_weapon(String(saved_favorites[i])):
			favorites[i] = String(saved_favorites[i])
	ammo.clear()
	var saved_ammo = state.get("ammo", {})
	if saved_ammo is Dictionary:
		for k in saved_ammo:
			ammo[String(k)] = int(saved_ammo[k])
	slot = -1
	weapon = {}
	mag = 0
	var want := int(state.get("slot", -1))
	if want >= 0 and want < weapons.size():
		switch_to(want)
	else:
		_refresh_gun()
	_push_hud()

func switch_to_id(id: String) -> void:
	for i in range(weapons.size()):
		if weapons[i].id == id:
			switch_to(i)

func pick_favorite(i: int) -> void:
	if i >= 0 and i < favorites.size() and favorites[i] != "":
		switch_to_id(favorites[i])

## Steps forward (1) or back (-1) through the favorites, skipping empty places.
func cycle_weapon(step: int = 1) -> void:
	var list := favorites.filter(func(id): return has_weapon(String(id)))
	if list.is_empty():
		return
	var at := list.find(String(weapon.get("id", "")))
	switch_to_id(list[(0 if step > 0 else list.size() - 1) if at < 0 else posmod(at + step, list.size())])

## Puts a gun you carry in favorite place `i`, swapping if it already has another place.
func set_favorite(i: int, id: String) -> void:
	if i < 0 or i >= favorites.size() or not has_weapon(id):
		return
	var old := favorites.find(id)
	if old >= 0:
		favorites[old] = favorites[i]
	favorites[i] = id
	_push_hud()

func remove_favorite(id: String) -> void:
	var at := favorites.find(id)
	if at >= 0:
		favorites[at] = ""
		_push_hud()

## Rounds you have for a carried gun: in it, plus spare.
func rounds_for(id: String) -> int:
	for i in range(weapons.size()):
		if weapons[i].id == id:
			return (mag if i == slot else int(weapons[i].mag)) + int(ammo.get(String(weapon_stats(id).ammo), 0))
	return 0

# Display only. The existing rig still owns aim, hit detection and effects.
func _first_person_weapon() -> void:
	var id:=String(weapon.get("id","")) if first_person and slot>=0 and not _building() else ""
	if id!=_first_id:
		_first_id=id
		if _first_gun:
			_first_gun.queue_free()
			_first_gun=null
		if id!="":
			_first_gun=WeaponModels.make(id)
			player_camera.add_child(_first_gun)
	if not _first_gun: return
	var kick:=maxf(0.,1.-_since_shot*6.)
	var lowered:=1. if _reload_left>0 or sprinting else 0.
	_first_gun.position=Vector3(.09 if aiming else .19,(-.14 if aiming else -.2)-.08*lowered,-.39+.06*kick)
	_first_gun.rotation=Vector3(.14*kick-.38*lowered,.08,.14*lowered)

func _refresh_gun() -> void:
	if rig and rig.has_method("set_gun"):
		rig.set_gun(String(weapon.get("id", "")) if slot >= 0 else "")


func _weapon_timers(delta: float) -> void:
	_fire_cooldown -= delta
	_draw_left = maxf(0.,_draw_left-delta)
	_press_left = maxf(0., _press_left - delta)
	_since_shot += delta
	bloom = maxf(bloom - BLOOM_DECAY * delta, 0.0)
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			var take := mini(int(weapon.magazine) - mag, reserve)
			mag += take
			reserve -= take
			_push_hud()


func reloading() -> bool:
	return _reload_left > 0.0


func start_reload() -> void:
	if weapon.is_empty() or reloading() or mag >= int(weapon.magazine) or reserve <= 0:
		return
	_press_left = 0.0
	_reload_left = float(weapon.reload)*(.75 if founder_skill(5) else 1.)*(.5 if health.health<25 and founder_skill(8) else 1.)
	Sfx.play(self, "reload", global_position + Vector3.UP, -6.0, 0.03, 30.0)
	if hud and hud.has_method("toast"):
		hud.toast("Reloading")


func _handle_weapon() -> void:
	if mounted:
		_trigger_latched = true   # letting go of the turret doesn't fire your own gun
		_press_left = 0.0
		return
	if focus.firing:
		# The marked shots are going off; the trigger comes back when they're done.
		_press_left = 0.0
		_fire_held_last = intent.fire
		return
	if int(intent.get("swap", -1)) >= 0 and not _building():
		if int(intent.swap) >= 98:
			cycle_weapon(1 if int(intent.swap) == 99 else -1)
		else:
			pick_favorite(int(intent.swap))
		intent.swap = -1
	if _building():
		_trigger_latched = true
	elif _trigger_latched and not intent.fire:
		_trigger_latched = false
	if weapon.is_empty() or _building() or climbing:
		_press_left = 0.0
		_fire_held_last = false
		return
	if intent.reload:
		start_reload()
	elif mag <= 0 and reserve > 0 and not reloading():
		start_reload()   # an empty gun reloads itself
	var trigger: bool = intent.fire and not _trigger_latched
	if _trigger_latched:
		_press_left = 0.0
	var semi: bool = float(weapon.rate) < 3.0  # slow guns fire once per click
	if trigger and not _fire_held_last and _reload_left <= PRESS_BUFFER:
		_press_left = PRESS_BUFFER
	_fire_held_last = trigger
	if cover:
		if not _cover_ready():
			# Retain one press during the rise, never a blind shot while tucked.
			_cover_press = peeking and (_cover_press or _press_left>0.)
			_press_left = 0.
			return
		if _cover_press:
			_press_left = PRESS_BUFFER
			_cover_press = false
	if (_press_left <= 0.0 and (semi or not trigger)) or _fire_cooldown > 0.0 or reloading():
		return
	_press_left = 0.0
	if mag <= 0:
		if reserve <= 0:
			Sfx.play(self, "empty", global_position + Vector3.UP, -6.0, 0.05, 20.0)
		start_reload()
		return
	fire()


## Where the crosshair is pointing in the world (for the arms to aim the gun at).
func _crosshair_point() -> Vector3:
	if player_camera == null:
		return global_position + Vector3.FORWARD * 50.0
	var cam := player_camera.get_camera_transform()
	var to := cam.origin - cam.basis.z * 150.0
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.origin, to, 1 | 4, [get_rid()]))
	return hit.position if not hit.is_empty() and (hit.position - global_position).dot(-cam.basis.z) > .36 else to

func current_spread() -> float:
	if aiming and _since_shot >= FIRST_SHOT_PAUSE and Vector2(velocity.x, velocity.z).length() < 0.5 and is_on_floor():
		return 0.0
	var s := ADS_SPREAD if aiming else HIP_SPREAD
	if not is_on_floor():
		s *= AIR_SPREAD_SCALE
	elif Vector2(velocity.x, velocity.z).length() > 0.5:
		s *= MOVE_SPREAD_SCALE
	if crouching:
		s *= CROUCH_SPREAD_SCALE
	return s + bloom * (0.4 if aiming else 1.0)


## How far off a shot can go, in degrees. Aiming down sights (the dot) is exact; from the
## hip it lands anywhere inside the crosshair, which widens as you run, jump and keep firing.
func shot_spread() -> float:
	return 0.0 if aiming and is_on_floor() else current_spread()

## Fires one shot along the crosshair. Returns the hit (empty if nothing was hit).
## `mark` ({alien, point, head}, from focus.gd) sends it at that spot on that alien instead.
func fire(mark := {}) -> Dictionary:
	if mounted or (cover and not _cover_ready()) or dead or mag <= 0 or weapon.is_empty() or reloading() or _building() or mantling or climbing:
		return {}
	var scatter := shot_spread() if mark.is_empty() else 0.0  # before this shot widens it
	mag -= 1
	_fire_cooldown = 1.0 / float(weapon.rate)
	_since_shot = 0.0
	sprinting = false
	get_tree().call_group("combat_director", "gunshot", self, global_position)
	bloom += BLOOM_PER_SHOT
	var space := get_world_3d().direct_space_state
	var cam := player_camera.get_camera_transform()
	var aim := -cam.basis.z
	if exhausted and mark.is_empty():
		var phase=Time.get_ticks_msec()*.004
		aim=(aim+cam.basis.x*sin(phase)*.022+cam.basis.y*cos(phase*1.3)*.012).normalized()
	if scatter > 0.0:
		# Anywhere inside the crosshair, more often near the middle.
		var off := Vector2.from_angle(randf() * TAU) * tan(deg_to_rad(scatter)) * randf()
		aim = (aim + cam.basis.x * off.x + cam.basis.y * off.y).normalized()
	var reach := float(weapon.range)
	var exclude := [get_rid()]
	var view := space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.origin, cam.origin + aim * (reach + spring.spring_length), 1 | 4, exclude))
	var target_point: Vector3 = view.position if not view.is_empty() else cam.origin + aim * (reach + spring.spring_length)
	if not mark.is_empty():
		target_point = mark.point
	# The bullet leaves the gun, so cover in front of you blocks it even if the crosshair is clear.
	var muzzle := global_position + Vector3.UP * (.72 if sliding else (.9 if crouching else (1.5 if cover else 1.35))) + cam.basis.x * .21
	if rig and rig.muzzle:
		rig.present(target_point)
		# Shots start at the revolver's barrel, unless the gun pokes through a wall
		# right in front of you; then they start from the body's line.
		var gun_tip: Vector3 = rig.muzzle_position()
		if (target_point-gun_tip).dot(aim) > 0.0 and space.intersect_ray(PhysicsRayQueryParameters3D.create(muzzle, gun_tip, 1 | 4, exclude)).is_empty():
			muzzle = gun_tip
	var shot_dir := (target_point-muzzle).normalized()
	# A camera scraping cover behind the body should never reverse the shot.
	if shot_dir.dot(aim) <= 0.:
		shot_dir = aim
	var shot := space.intersect_ray(PhysicsRayQueryParameters3D.create(muzzle, muzzle+shot_dir*reach,1 | 4,exclude))
	# The body is a little wider than its collision capsule in some poses, so a marked shot
	# that reaches its spot counts. Walls and other aliens in the way still take the bullet.
	if not mark.is_empty() and is_instance_valid(mark.alien) and shot.get("collider") != mark.alien \
			and (shot.is_empty() or muzzle.distance_to(shot.position) > muzzle.distance_to(target_point)):
		shot = {"position": target_point, "normal": -shot_dir, "collider": mark.alien}
	var hit := {}
	var land := Callable()
	var rifle := WeaponModels.kind_of(String(weapon.id)) == "rifle"
	Fx.burst(self, "muzzle_rifle" if rifle else "muzzle_revolver", muzzle, shot_dir)
	Sfx.play(self, "rifle" if rifle else "shot", muzzle, 0.0, 0.06, 400.0)
	add_shake(0.26 if rifle else 0.19)
	if not shot.is_empty():
		hit = shot
		var target = shot.collider
		var surface := Fx.surface_of(target)
		var stage := get_tree().current_scene if get_tree().current_scene else get_tree().root
		land = Fx.impact.bind(stage, shot.position, shot.normal, surface)
		Sfx.play(self, "splat", shot.position, -5.0, 0.15, 60.0)
		if surface != "alien" and surface != "flesh":
			Sfx.play(self, "impact_" + surface, shot.position, -13.0, 0.15, 60.0)
		if target and target.has_method("take_damage"):
			# A fatal hit removes the scout from its team immediately.
			var enemy: bool = target.is_in_group("aliens")
			var was_alive: bool = not target.has_method("is_alive") or target.is_alive()
			var info := {"source": self, "kind": "bullet"}
			if not mark.is_empty() and target == mark.alien:
				info["head"] = mark.head
			if target is WallDamage.Buildable:
				WallDamage.strike(target, float(weapon.damage), shot.position, shot.normal, info)
			else:
				var amount=float(weapon.damage)*(1.+.3*int(founder_skill(9)))
				if get_parent().get("campaign"):amount+=float(weapon.damage)*.15*get_parent().campaign.community.rank("Gunsmith")
				if enemy and was_alive and not target.has_meta("opening_hit"):
					target.set_meta("opening_hit",true)
					if founder_skill(30) and target.get("target")==null:amount*=2
					if founder_skill(7) and target.is_physics_processing():target.set_meta("trip",2.)
					if founder_skill(36):
						for other in get_tree().get_nodes_in_group("aliens"):
							if other!=target and other.is_alive() and other.global_position.distance_to(target.global_position)<3.:
								other.take_damage(amount*.5,other.global_position,Vector3.UP,{"source":self,"kind":"splash"})
				target.take_damage(amount, shot.position, shot.normal, info)
			hit_target.emit(target, float(weapon.damage))
			if enemy and was_alive and hud and hud.has_method("hitmarker"):
				var killed: bool = not is_instance_valid(target) or (target.has_method("is_alive") and not target.is_alive())
				var kind := "kill" if killed else ("head" if info.get("head", false) else "hit")
				hud.hitmarker(kind)
				Sfx.play_ui(self, "hitmarker" if kind == "hit" else kind, -7.5 if killed else -10.0, 0.0 if killed else 0.06)
	Bananas.shot(self, muzzle, hit.position if not hit.is_empty() else muzzle + shot_dir * minf(reach, 70.0), land, 1.35 if rifle else 1.0)
	var kick := minf(RECOIL_KICK * (1.72 if rifle else 1.0), maxf(0.,.55-orbit.rotation.x))
	_recoil += kick
	orbit.rotation.x += kick
	fired.emit(hit)
	_push_hud()
	return hit


func _push_hud() -> void:
	if hud == null or not active:
		return
	if hud.has_method("set_health") and health:
		hud.set_health(health.health, health.max_health, health.armor, health.max_armor)
	if hud.has_method("set_stamina"):
		hud.set_stamina(stamina / STAMINA_MAX, stamina_locked)
	if hud.has_method("set_weapon"):
		if weapon.is_empty():
			hud.set_weapon("Unarmed", -1, -1, false)
		else:
			hud.set_weapon(String(weapon.name), mag, reserve, reloading())
	if hud.has_method("set_guns"):
		hud.set_guns(favorites, String(weapon.get("id", "")), rounds_for)
	if hud.has_method("set_spread"):
		hud.set_spread(current_spread(), aiming)


# ---------------------------------------------------------------- animation

# Only scuff the actual dirt collider. Porch boards, roofs and wet creek
# crossings should never produce the same dry boot wake.
func _scuff() -> void:
	if not is_instance_valid(_terrain): return
	var ankle: Vector3 = rig.sk.to_global(rig.pose[5 if rig.cycle<.5 else 12].origin)
	if sliding: ankle = global_position
	var floor_hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(ankle+Vector3.UP*.23,ankle-Vector3.UP*.38,1))
	if floor_hit.is_empty() or floor_hit.collider.get_parent()!=_terrain: return
	var at: Vector3 = floor_hit.position
	if absf(at.y-_terrain.ground_height(at.x,at.z))>.105 or _terrain.water_depth(at.x,at.z)>.015: return
	var dust := DustBurst.new()
	dust.effect = "skid" if sliding else "step"
	dust.top_level = true
	dust.transform = Transform3D(Basis.looking_at((Vector3.UP*2.-Vector3(velocity.x,0,velocity.z)).normalized()),at+Vector3.UP*.046)
	_terrain.add_child(dust)

func _animate(delta: float) -> void:
	idle_time += delta
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	pace = lerpf(pace, clampf(horizontal_speed / 6.0, 0, 1), 1.0 - exp(-9.0 * delta))
	_cover_pose = lerpf(_cover_pose,1. if cover and not peeking else 0.,1.-exp(-17.*delta))
	crouch_amount = lerpf(crouch_amount, 1.0 if crouching else 0.0, 1.0 - exp(-14.0 * delta))
	phase += delta * (horizontal_speed * 1.75 + 1.0)
	var stride := sin(phase) * pace * (0.0 if sliding else 1.0)
	var airborne := not is_on_floor() and not mantling
	if rig:
		visual.position.y = .88 if riding else 0.0
		body_pivot.scale = Vector3.ONE
		body_pivot.rotation = Vector3.ZERO
		body_pivot.position = Vector3.ZERO
		_land_impact = maxf(_land_impact - delta * 3.5, 0.0)
		var yaw_rate := angle_difference(_last_yaw, visual.rotation.y) / maxf(delta, 0.0001)
		_last_yaw = visual.rotation.y
		rig.update({
			"velocity": Vector3.ZERO if riding else velocity,
			"plant": not riding and is_on_floor() and not mantling and not sliding,
			"draw": _draw_left/DRAW_TIME,
			"mantle_phase": _mantle_t,
			"aim_point": _crosshair_point() if aiming or _since_shot<.67 else global_position+_aim_forward()*50.+Vector3.UP*1.5,
			"sprint": sprinting and not riding,
			"land": _land_impact,
			"yaw_rate": yaw_rate,
			"reaction": -.54*_hurt_side*_hurt_pose(),
			"flinch": .055*_hurt_pose(),
			"aiming": 1.0 if (aiming or (not cover and _since_shot < 0.6)) and not _building() and _reload_left <= 0.0 and not weapon.is_empty() else 0.0,
			"crouch": crouch_amount, "cover": _cover_pose,
			"wall": 0.0 if not cover else (1.0 if cover.side >= 0 else -1.0),
			"ladder": _rungs, "ledge": _ledge,
			"slide": 1.0 if sliding else smoothstep(0.,.14,_cover_slide),
			"air": 1.0 if airborne and not riding else 0.0,
			"recoil": smoothstep(-.014,.023,_since_shot)*(1.-smoothstep(.028,.207,_since_shot)),
			"reload": 1.0 - _reload_left / float(weapon.get("reload", 1.8)) if _reload_left > 0.0 else -1.0,
			"mantle": 1.0 if mantling else 0.0,
			"climb": climbing,
			"dead": dead,
		}, delta)
		if burdened:
			_hug()
		_skid_timer = maxf(0.,_skid_timer-delta)
		if sliding and is_on_floor() and horizontal_speed>3. and _skid_timer<=0.:
			_skid_timer = .115
			_scuff()
		if rig.footfall and is_on_floor() and not sliding and not mantling and not climbing:
			var volume := -16. if crouching else (-9. if horizontal_speed>5. else -12.)
			Sfx.play(self,"step",global_position,volume,.066,40.)
			if horizontal_speed>4.1:
				_scuff()
		return
	left_leg.rotation.x = stride * 0.8 - crouch_amount * 0.9 if not airborne else -0.35
	right_leg.rotation.x = -stride * 0.8 - crouch_amount * 0.9 if not airborne else 0.25
	left_knee.rotation.x = maxf(0, -sin(phase)) * pace * 0.95 + crouch_amount * 1.3 if not airborne else 0.65
	right_knee.rotation.x = maxf(0, sin(phase)) * pace * 0.95 + crouch_amount * 1.3 if not airborne else 0.85
	if aiming or _since_shot < 0.6:
		left_arm.rotation.x = -1.35
		right_arm.rotation.x = -1.45
	else:
		left_arm.rotation.x = -stride * 0.65 if not airborne else -0.65
		right_arm.rotation.x = stride * 0.65 if not airborne else -0.45
	if mantling:
		left_arm.rotation.x = -2.6
		right_arm.rotation.x = -2.6
	left_arm.rotation.z = 0.10 + pace * 0.06
	right_arm.rotation.z = -0.10 - pace * 0.06
	visual.position.y = -crouch_amount * 0.42
	torso.position.y = 0.96 + absf(cos(phase)) * pace * 0.035 + sin(idle_time * 2.1) * 0.006
	torso.rotation.z = stride * 0.025
	torso.rotation.x = -pace * 0.07 - crouch_amount * 0.25 + (0.35 if sliding else 0.0)
	head.rotation.y = sin(idle_time * 0.6) * (1.0 - pace) * 0.035

## Arms round the crate in front of you.
func _hug() -> void:
	var chest: Transform3D = rig.pose[1]
	for j in 2:
		var side := float(j * 2 - 1)
		rig._solve(6 + 7 * j, chest.origin + Vector3(side * 0.28, -0.02, 0.4), Vector3(side * 0.6, -0.8, -0.4), Basis.from_euler(Vector3(-1.2, 0.0, 0.1 * side)))
		rig.fingers_pose(j, rig.pose[8 + 7 * j].basis, 0.6, 0.0)
	if rig.gun:
		rig.gun.visible = false
	rig.apply_pose()

func _material(key: String, color: Color, roughness: float = 0.8, metallic: float = 0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	mats[key] = material
	return material

func _pivot(parent: Node3D, label: String, pos: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = label
	node.position = pos
	parent.add_child(node)
	return node

func _mesh(parent: Node3D, mesh: Mesh, material: Material, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node

func _ellipsoid(parent: Node3D, pos: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 20
	mesh.rings = 10
	var node := _mesh(parent, mesh, material, pos)
	node.scale = size
	return node

func _box(parent: Node3D, pos: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, mesh, material, pos)

func _limb(parent: Node3D, pos: Vector3, height: float, radius_top: float, radius_bottom: float, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.height = height
	mesh.top_radius = radius_top
	mesh.bottom_radius = radius_bottom
	mesh.radial_segments = 16
	return _mesh(parent, mesh, material, pos)

func _strap(parent: Node3D, from: Vector3, to: Vector3, width: float, material: Material) -> MeshInstance3D:
	var node := _box(parent, (from + to) / 2.0, Vector3(width, from.distance_to(to), 0.025), material)
	var direction := (to - from).normalized()
	var cross := Vector3.UP.cross(direction)
	if cross.length() > 0.001:
		node.quaternion = Quaternion(cross.normalized(), acos(clampf(Vector3.UP.dot(direction), -1, 1)))
	return node

func _build_survivor() -> void:
	_material("skin", Color("c88760"), 0.88)
	_material("skin_light", Color("da9970"), 0.85)
	_material("teal", Color("1b666b"), 0.9)
	_material("teal_light", Color("328b88"), 0.85)
	_material("shirt", Color("e6d6ae"), 0.95)
	_material("pants", Color("a18758"), 0.92)
	_material("pants_dark", Color("7d6846"), 0.94)
	_material("leather", Color("49372c"), 0.9)
	_material("boots", Color("293538"), 0.83)
	_material("hair", Color("242c31"), 0.9)
	_material("metal", Color("96a6a1"), 0.46, 0.35)
	_material("amber", Color("e6ab45"), 0.76)
	_material("eye", Color("e8dfce"), 0.6)
	_material("pupil", Color("163b39"), 0.6)
	# Softly shaped trouser hips, with articulated legs and knees.
	_ellipsoid(visual, Vector3(0, 0.94, 0), Vector3(0.43, 0.26, 0.30), mats.pants)
	left_leg = _build_leg(visual, -0.115, "Left")
	right_leg = _build_leg(visual, 0.115, "Right")
	torso = _pivot(visual, "Torso", Vector3(0, 0.96, 0))
	_ellipsoid(torso, Vector3(0, 0.28, 0), Vector3(0.53, 0.63, 0.32), mats.teal)
	# Shoulders and vest panels deliberately exaggerate the readable ranger silhouette.
	_ellipsoid(torso, Vector3(0, 0.46, 0), Vector3(0.62, 0.25, 0.32), mats.teal)
	_ellipsoid(torso, Vector3(0, 0.33, -0.146), Vector3(0.19, 0.40, 0.045), mats.shirt)
	for side in [-1, 1]:
		_ellipsoid(torso, Vector3(side * 0.16, 0.32, -0.139), Vector3(0.17, 0.44, 0.07), mats.teal_light)
		_strap(torso, Vector3(side * 0.18, 0.51, -0.16), Vector3(side * 0.13, 0.03, -0.16), 0.049, mats.leather)
		_box(torso, Vector3(side * 0.18, 0.19, -0.191), Vector3(0.09, 0.11, 0.045), mats.leather)
		_box(torso, Vector3(side * 0.18, 0.22, -0.219), Vector3(0.085, 0.025, 0.008), mats.amber)
	# Utility belt, buckle, and asymmetrical field pouch.
	_ellipsoid(torso, Vector3(0, 0.02, 0), Vector3(0.45, 0.10, 0.33), mats.leather)
	_box(torso, Vector3(0, 0.025, -0.174), Vector3(0.085, 0.065, 0.019), mats.metal)
	_box(torso, Vector3(0, 0.025, -0.187), Vector3(0.049, 0.037, 0.007), mats.leather)
	_ellipsoid(torso, Vector3(0.24, -0.02, 0.02), Vector3(0.15, 0.24, 0.16), mats.leather)
	left_arm = _build_arm(torso, -1)
	right_arm = _build_arm(torso, 1)
	# Worn shoulder guard and orange cloth tab give the design a distinct side profile.
	_ellipsoid(right_arm, Vector3(0.02, -0.06, 0), Vector3(0.22, 0.17, 0.24), mats.metal)
	_box(left_arm, Vector3(-0.057, -0.16, -0.01), Vector3(0.025, 0.14, 0.14), mats.amber)
	# Practical bedroll backpack, visible in third person.
	_ellipsoid(torso, Vector3(0, 0.26, 0.205), Vector3(0.36, 0.43, 0.23), mats.pants_dark)
	_ellipsoid(torso, Vector3(0, 0.30, 0.31), Vector3(0.26, 0.24, 0.08), mats.pants)
	for side in [-1, 1]:
		_box(torso, Vector3(side * 0.10, 0.28, 0.34), Vector3(0.033, 0.35, 0.018), mats.leather)
	var roll := _limb(torso, Vector3(0, 0.48, 0.24), 0.42, 0.075, 0.075, mats.teal_light)
	roll.rotation.z = PI / 2
	# Neck, jaw and facial features.
	_limb(torso, Vector3(0, 0.60, 0), 0.16, 0.072, 0.09, mats.skin)
	head = _pivot(torso, "Head", Vector3(0, 0.74, -0.006))
	_ellipsoid(head, Vector3(0, 0.015, 0), Vector3(0.24, 0.31, 0.245), mats.skin)
	_ellipsoid(head, Vector3(0, -0.066, -0.038), Vector3(0.205, 0.17, 0.18), mats.skin_light)
	for side in [-1, 1]:
		_ellipsoid(head, Vector3(side * 0.121, 0.0, 0.0), Vector3(0.042, 0.075, 0.05), mats.skin)
		_ellipsoid(head, Vector3(side * 0.047, 0.036, -0.112), Vector3(0.055, 0.025, 0.016), mats.eye)
		_ellipsoid(head, Vector3(side * 0.045, 0.035, -0.122), Vector3(0.020, 0.021, 0.009), mats.pupil)
		var brow := _box(head, Vector3(side * 0.047, 0.058, -0.116), Vector3(0.060, 0.013, 0.014), mats.hair)
		brow.rotation.z = side * -0.12
	_ellipsoid(head, Vector3(0, -0.005, -0.129), Vector3(0.040, 0.064, 0.047), mats.skin_light)
	_box(head, Vector3(0, -0.064, -0.121), Vector3(0.063, 0.010, 0.009), mats.leather)
	# Close sides with a swept sculpted crest, rather than a spherical hair cap.
	_ellipsoid(head, Vector3(0, 0.109, 0.014), Vector3(0.249, 0.137, 0.242), mats.hair)
	for i in range(5):
		var tuft := _ellipsoid(head, Vector3(-0.077 + i * 0.034, 0.153 + (i % 2) * 0.011, -0.01), Vector3(0.075, 0.09, 0.20), mats.hair)
		tuft.rotation.z = -0.35
		tuft.rotation.x = 0.20

func _build_arm(parent: Node3D, side: int) -> Node3D:
	var arm := _pivot(parent, "ArmLeft" if side < 0 else "ArmRight", Vector3(side * 0.29, 0.46, 0))
	_ellipsoid(arm, Vector3(0, -0.07, 0), Vector3(0.21, 0.25, 0.23), mats.teal)
	_limb(arm, Vector3(0, -0.22, 0), 0.20, 0.077, 0.057, mats.skin)
	_ellipsoid(arm, Vector3(0, -0.31, 0), Vector3(0.12, 0.13, 0.125), mats.skin)
	var forearm := _pivot(arm, "Forearm", Vector3(0, -0.31, 0))
	forearm.rotation.x = -0.22
	_limb(forearm, Vector3(0, -0.115, 0), 0.22, 0.064, 0.042, mats.skin)
	_limb(forearm, Vector3(0, -0.20, 0), 0.09, 0.052, 0.046, mats.leather)
	_ellipsoid(forearm, Vector3(0, -0.285, -0.013), Vector3(0.095, 0.13, 0.095), mats.boots)
	_ellipsoid(forearm, Vector3(-side * 0.04, -0.26, -0.035), Vector3(0.04, 0.08, 0.045), mats.boots)
	return arm

func _build_leg(parent: Node3D, x: float, label: String) -> Node3D:
	var leg := _pivot(parent, label + "Hip", Vector3(x, 0.94, 0))
	_limb(leg, Vector3(0, -0.19, 0), 0.38, 0.107, 0.082, mats.pants)
	_ellipsoid(leg, Vector3(0, -0.20, 0), Vector3(0.215, 0.40, 0.235), mats.pants)
	_box(leg, Vector3(signf(x) * 0.089, -0.20, 0), Vector3(0.056, 0.16, 0.13), mats.pants_dark)
	var knee := _pivot(leg, label + "Knee", Vector3(0, -0.40, 0))
	if x < 0:
		left_knee = knee
	else:
		right_knee = knee
	_ellipsoid(knee, Vector3(0, -0.015, -0.074), Vector3(0.14, 0.15, 0.075), mats.boots)
	_limb(knee, Vector3(0, -0.19, 0), 0.36, 0.075, 0.052, mats.pants_dark)
	_limb(knee, Vector3(0, -0.29, -0.005), 0.21, 0.078, 0.068, mats.boots)
	_ellipsoid(knee, Vector3(0, -0.43, -0.065), Vector3(0.17, 0.145, 0.30), mats.boots)
	_box(knee, Vector3(0, -0.475, -0.055), Vector3(0.17, 0.035, 0.285), mats.leather)
	for j in range(3):
		_box(knee, Vector3(0, -0.375 - j * 0.022, -0.128), Vector3(0.10, 0.011, 0.012), mats.pants)
	return leg
