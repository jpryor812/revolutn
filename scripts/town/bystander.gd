extends Node3D
## Somebody who stays put and has things to say: Doña Remedios in the plaza, Captain Hale
## on the dock. Turns to whoever comes near.

const Art = preload("res://scripts/town/town_art.gd")
const Rig = preload("res://scripts/anim/frontier_rig.gd")

var rig: Node3D
var visual: Node3D
var watch: Node3D
var rest_yaw := 0.0
var label: Label3D
var size := 1.0
var seated := false     # sits facing its rest direction rather than turning to watch

func setup(title: String, art: String, tint: String, at: Vector3, yaw: float, who_to_watch: Node3D, scale_by := 0.95) -> void:
	watch = who_to_watch
	rest_yaw = yaw
	size = scale_by
	position = at
	visual = Node3D.new()
	visual.rotation.y = yaw
	add_child(visual)
	var body:Skeleton3D=preload("res://assets/models/characters/cast/officer.scn").instantiate() if art=="envoy" else Art.person(art,tint)
	body.scale = Vector3.ONE * size
	visual.add_child(body)
	rig = Rig.new()
	visual.add_child(rig)
	rig.setup(body,art=="envoy")
	if art=="envoy": rig.set_gun("")
	label = Label3D.new()
	label.text = title
	label.font_size = 34
	label.outline_size = 10
	label.pixel_size = 0.0044
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color("ffe08a")
	label.position.y = 2.2 * size
	label.visibility_range_end = 30.0
	add_child(label)

var fishing: RefCounted
var greeted:=false
var previous=Vector3.INF
var _last_frame:=-1
var _elapsed:=0.
func _physics_process(dt: float) -> void:
	var velocity=(position-previous)/dt if previous.is_finite() else Vector3.ZERO
	previous=position
	if not is_instance_valid(watch):
		return
	var to := watch.global_position - global_position
	var d := Vector2(to.x, to.z).length()
	label.scale = Vector3.ONE * clampf(d / 6.0, 0.45, 1.0)   # no billboard when you're face to face
	if d>13.: greeted=false
	if d > 60.0:
		return
	var yaw := atan2(to.x, to.z) if d < 9.0 and not seated else rest_yaw
	if fishing:
		# Keep the line seaward and glance over the shoulder at visitors.
		yaw=clampf(yaw,-.88,.88)
	if velocity.length_squared()>.1: yaw=atan2(velocity.x,velocity.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, yaw, 1.0 - exp(-3.0 * dt))
	_elapsed+=dt
	var frame:=Engine.get_process_frames()
	if _last_frame==frame: return
	var interval:=1 if d<14. else (2 if d<30. else 4)
	if _last_frame>=0 and (frame+get_instance_id())%interval!=0 and _elapsed<.14: return
	_last_frame=frame
	var ahead := Vector3(sin(visual.rotation.y), 0.05, cos(visual.rotation.y))
	var look: Vector3 = watch.head_point() if d < 9.0 and watch.has_method("head_point") else global_position + ahead * 20.0 + Vector3.UP * 1.4
	var state:={"velocity":velocity,"aim_point":look}
	if seated and rig.cloth: rig.cloth.on_bench=true
	if fishing:
		state.work_pose=fishing
		fishing.visitor=d<8.
	if d<8. and not seated and velocity.length_squared()<.1:
		rig.look_at_point(look,.36)
		if not greeted and (fishing or label.text=="Captain Hale"):
			greeted=true
			rig.play_gesture("wave")
	rig.update(state,_elapsed)
	_elapsed=0.
